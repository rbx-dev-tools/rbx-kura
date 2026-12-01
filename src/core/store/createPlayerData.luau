-- Builds one instance of the library over the services it is given (design 3, 9): its registry of
-- slices and operations, its sessions, its signals. Two instances share nothing, and no module
-- has state at require time. The core names no Roblox global: everything comes in as a port.
--
-- The registries keep declarations with their types erased, so one table holds the slices of
-- every feature. The functions below give each call its types back from the handle it is given:
-- `Slice<T>` and `Operation<A, R>`. Every cast in this file is that one step, in one direction or
-- the other, and each value that comes back was checked at run time against the declaration its
-- handle came from.
local ControlTypes = require("../control/ControlTypes")
local OperationTypes = require("../operations/OperationTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local StoreTypes = require("./StoreTypes")
local addToList = require("../../libraries/addToList")
local applyAll = require("./applyAll")
local callerSite = require("../../libraries/callerSite")
local checkNames = require("../control/checkNames")
local closeSessions = require("../session/closeSessions")
local createBudget = require("../budget/createBudget")
local createHost = require("./createHost")
local createSignals = require("./createSignals")
local declareOperation = require("../operations/declareOperation")
local declareRecordMigration = require("../slices/declareRecordMigration")
local declareSlice = require("../slices/declareSlice")
local exitRefusal = require("../session/exitRefusal")
local forcedSaveRefused = require("../session/forcedSaveRefused")
local loadSession = require("../session/loadSession")
local modeTransforms = require("../session/modeTransforms")
local nameRecord = require("../naming/nameRecord")
local observe = require("./observe")
local readEnvironment = require("../control/readEnvironment")
local resolveContext = require("../naming/resolveContext")
local resolveOptions = require("../control/resolveOptions")
local startRelease = require("../session/startRelease")
local teleportSession = require("../session/teleportSession")
local update = require("./update")

type Id = PlayerDataTypes.Id
type Slice<T> = PlayerDataTypes.Slice<T>
type Operation<A, R> = PlayerDataTypes.Operation<A, R>
type Result<R> = PlayerDataTypes.Result<R>

local function createPlayerData(
    services: ServiceTypes.Services,
    config: PlayerDataTypes.Config
): PlayerDataTypes.PlayerData
    local isStudio = services.server.isStudio
    checkNames("instance", config, "createPlayerData")
    local environment: ControlTypes.Environment = readEnvironment(services.server)
    local warnedOptions: { [string]: boolean } = {}
    local settings = resolveOptions(config, nil, nil, environment, warnedOptions, services.report.warn)
    local context: SessionTypes.Context = {
        services = services,
        budget = createBudget(services, settings.budgetReserve),
        naming = resolveContext({
            game = config.game,
            dataVersion = config.dataVersion,
            environment = config.environment,
            place = config.place,
            testRun = config.testRun,
        }, isStudio),
        slices = {
            slices = {},
            order = {},
            encodeJson = if services.json then services.json.encode else nil,
            detectYields = settings.detectYields,
        },
        operations = {},
        signals = createSignals(services.report.fail, settings.detectYields),
        sessions = {},
        held = {},
        acquired = {},
        plugins = {},
        endListeners = {},
        loads = 0,
        closing = false,
        closeStart = nil,
        averageWarned = false,
        mode = settings.mode,
        environment = environment,
        settings = settings,
        debug = settings.debug,
        transforms = modeTransforms(settings.mode),
        freshReadBeforeWrite = settings.freshReadBeforeWrite,
        strictUpdates = settings.strictUpdates,
        detectYields = settings.detectYields,
        slowCopyWarned = {},
        collectors = {},
        listeners = {},
        binders = {},
        allowHooks = {},
        origins = {},
        raise = services.report.fail,
    }
    services.server.bindToClose(function()
        closeSessions(context)
    end)

    -- The declarations of the slices as the game gave them: an operation's settings are resolved
    -- over its slice's (design 18.1).
    local sliceDefinitions: { [string]: unknown } = {}

    local function keyOf(handle: { key: string }): string
        if context.slices.slices[handle.key] == nil then
            error(`the slice "{handle.key}" was not declared on this instance`, 0)
        end
        return handle.key
    end

    local function slice<T>(definition: PlayerDataTypes.SliceDefinition<T>): Slice<T>
        local label = `the slice "{tostring(definition.key)}"`
        checkNames("slice", definition, label)
        if context.mode == "unlocked" and (definition.totals ~= nil or definition.uniques ~= nil) then
            error(`{label} declares value (totals or uniques): an unlocked instance holds none (C3)`, 0)
        end
        for _, plugin in context.plugins do
            if table.find(plugin.zones, definition.key) ~= nil then
                error(
                    `{label} at {callerSite()} is named like the zone "{definition.key}" of the plug-in "{plugin.name}" (A15)`,
                    0
                )
            end
        end
        local own = resolveOptions(config, definition, nil, environment, warnedOptions, services.report.warn)
        -- T is erased for the registry; the copy carries the settings in force for the slice.
        local erased: SliceTypes.Definition = table.clone((definition :: unknown) :: SliceTypes.Definition)
        erased.maxBytes = own.maxBytes
        erased.refuseBuffers = own.refuseBuffers
        erased.freezeValues = own.freezeValues
        erased.writes = own.writes
        erased.doubleRun = own.doubleRun
        erased.replayCheck = own.replayCheck
        erased.validateEveryWrite = own.validateEveryWrite
        erased.site = callerSite()
        local entry = declareSlice(context.slices, erased)
        sliceDefinitions[entry.key] = definition
        local handle: Slice<T> = { key = entry.key, default = definition.default }
        return handle
    end

    local function operation<T, A, R>(definition: PlayerDataTypes.OperationDefinition<T, A, R>): Operation<A, R>
        checkNames("operation", definition, `the operation "{tostring(definition.name)}"`)
        local sliceKey = keyOf(definition.slice)
        local own = resolveOptions(
            config,
            sliceDefinitions[sliceKey],
            definition,
            environment,
            warnedOptions,
            services.report.warn
        )
        local erased: OperationTypes.Definition = {
            name = definition.name,
            slice = sliceKey,
            writes = own.writes,
            -- T, A and R are erased for the registry.
            run = (definition.run :: unknown) :: OperationTypes.Run,
            category = definition.category,
            once = (definition.once :: unknown) :: OperationTypes.Once?,
            site = callerSite(),
        }
        local entry = declareOperation(context.operations, context.slices, erased)
        local handle: Operation<A, R> = { name = entry.name, slice = entry.slice }
        return handle
    end

    local function recordMigration(definition: PlayerDataTypes.RecordMigration)
        declareRecordMigration(context.slices, definition)
    end

    local function read<T>(id: Id, handle: Slice<T>): T?
        local session = context.held[id]
        if session == nil then
            return nil
        end
        -- The value of this slice passed the declaration the handle came from: it is a T.
        return (session.data[keyOf(handle)] :: unknown) :: T?
    end

    local function updateSlice<T>(id: Id, handle: Slice<T>, edit: (data: T) -> T?): Result<T>
        -- `edit` is given the value of its own slice, which is a T.
        local outcome = update(context, id, keyOf(handle), (edit :: unknown) :: StoreTypes.Edit)
        if outcome.ok then
            -- What `edit` returned, checked against the slice.
            return { ok = true, value = (outcome.value :: unknown) :: T }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
    end

    local function apply<A, R>(id: Id, handle: Operation<A, R>, args: A): Result<R>
        local outcome, results = applyAll(context, { { id = id, operation = handle.name, args = args } })
        if outcome.ok then
            -- The second result of the `run` this handle was declared with: an R.
            return { ok = true, value = (results[1] :: unknown) :: R }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
    end

    local function step<A, R>(id: Id, handle: Operation<A, R>, args: A): PlayerDataTypes.Step
        return { id = id, operation = handle.name, args = args }
    end

    local function applySteps(steps: { PlayerDataTypes.Step }): Result<{ unknown }>
        local outcome, results = applyAll(context, steps)
        if outcome.ok then
            return { ok = true, value = results }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
    end

    local function changed<T>(
        handle: Slice<T>,
        listener: (id: Id, new: T, old: T, operation: string?) -> ()
    ): PlayerDataTypes.Cleanup
        -- The listener is given values of its own slice, which are T.
        local erased: SessionTypes.Listener = (listener :: unknown) :: SessionTypes.Listener
        return addToList(context.listeners, keyOf(handle), erased)
    end

    local function beforeSave<T>(handle: Slice<T>, collect: (id: Id, data: T) -> T?): PlayerDataTypes.Cleanup
        -- The collector is given the value of its own slice, which is a T.
        local erased: SessionTypes.Collector = (collect :: unknown) :: SessionTypes.Collector
        return addToList(context.collectors, keyOf(handle), erased)
    end

    local function saveAsync(id: Id): PlayerDataTypes.SaveOutcome
        local session = context.held[id]
        local lane = if session then session.lane else nil
        if lane == nil then
            return "NotOwned"
        end
        if session ~= nil and forcedSaveRefused(context, session) then
            -- Nothing was sent: the next periodic save carries the changes (E6).
            return "Failed"
        end
        return lane.ask("save").await().outcome
    end

    local function loadAsync(
        id: Id,
        cancelled: (() -> boolean)?,
        mode: PlayerDataTypes.LoadMode?
    ): Result<PlayerDataTypes.Session>
        local session, reason: PlayerDataTypes.Reason? = loadSession(context, id, cancelled, mode or "ask")
        if session == nil then
            return { ok = false, reason = reason or "Cancelled" }
        end
        return { ok = true, value = session.handle }
    end

    local function releaseAsync(handle: PlayerDataTypes.Session): PlayerDataTypes.SaveOutcome
        local session = context.held[handle.id]
        if session == nil or session.sessionId ~= handle.sessionId then
            -- That session ended already: a release takes the session, never the id.
            return "NotOwned"
        end
        local release = startRelease(context, session, "Saved")
        if release == nil then
            return session.endOutcome
        end
        return release.await().outcome
    end

    return {
        slice = slice,
        operation = operation,
        recordMigration = recordMigration,
        read = read,
        update = updateSlice,
        apply = apply,
        step = step,
        applyAll = applySteps,
        exitsOpen = function(id: Id): boolean
            local session = context.held[id]
            return session ~= nil and exitRefusal(context, session, nil) == nil
        end,
        saveAsync = saveAsync,
        loadAsync = loadAsync,
        releaseAsync = releaseAsync,
        teleportAsync = function(id: Id, send: () -> (), cancelled: (() -> boolean)?): Result<nil>
            return teleportSession(context, id, send, cancelled)
        end,
        sessionOf = function(id: Id): PlayerDataTypes.Session?
            local session = context.held[id]
            return if session ~= nil then session.handle else nil
        end,
        observe = function(bind: (id: Id) -> PlayerDataTypes.Cleanup?): PlayerDataTypes.Cleanup
            return observe(context, bind)
        end,
        changed = changed,
        beforeSave = beforeSave,
        allow = function(hook: PlayerDataTypes.AllowHook): PlayerDataTypes.Cleanup
            table.insert(context.allowHooks, hook)
            return function()
                local index = table.find(context.allowHooks, hook)
                if index ~= nil then
                    table.remove(context.allowHooks, index)
                end
            end
        end,
        setDebug = function(on: boolean)
            context.debug = on
            context.settings.debug = on
        end,
        signals = context.signals,
        nameOf = function(id: Id)
            return nameRecord(context.naming, id, isStudio)
        end,
        host = createHost(context),
    }
end

return createPlayerData
