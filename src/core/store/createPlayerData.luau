-- Builds one instance of the library over the services it is given (design 3, 9): its registry of
-- slices and operations, its sessions, its signals. Two instances share nothing, and no module
-- has state at require time. The core names no Roblox global: everything comes in as a port.
--
-- The registries keep declarations with their types erased, so one table holds the slices of
-- every feature. A slice comes back as its typed handle (`createSliceHandle`), which carries the
-- calls that take a function of its data; the calls below give each value its type back from the
-- handle they are given. Every cast in this file is that one step, and each value that comes back
-- was checked at run time against the declaration its handle came from.
local ControlTypes = require("../control/ControlTypes")
local LibraryFormat = require("../../libraries/LibraryFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local addAllowHook = require("./addAllowHook")
local applyAll = require("./applyAll")
local asTable = require("../../libraries/asTable")
local callerSite = require("../../libraries/callerSite")
local checkManifest = require("../naming/checkManifest")
local checkNames = require("../control/checkNames")
local closeSessions = require("../session/closeSessions")
local createBudget = require("../budget/createBudget")
local createHost = require("./createHost")
local createSignals = require("./createSignals")
local createSliceHandle = require("./createSliceHandle")
local createViews = require("../view/createViews")
local declareRecordMigration = require("../slices/declareRecordMigration")
local declareSlice = require("../slices/declareSlice")
local forcedSaveRefused = require("../session/forcedSaveRefused")
local loadSession = require("../session/loadSession")
local modeTransforms = require("../session/modeTransforms")
local moveRefusal = require("../session/moveRefusal")
local nameRecord = require("../naming/nameRecord")
local observe = require("./observe")
local readEnvironment = require("../control/readEnvironment")
local resolveContext = require("../naming/resolveContext")
local resolveOptions = require("../control/resolveOptions")
local restartSessions = require("../session/restartSessions")
local startRelease = require("../session/startRelease")
local teleportSession = require("../session/teleportSession")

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
            testers = config.testers,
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
        cancelRestart = nil,
        restartAt = nil,
        mode = settings.mode,
        environment = environment,
        settings = settings,
        debug = settings.debug,
        transforms = modeTransforms(settings.mode),
        freshReadBeforeWrite = settings.freshReadBeforeWrite,
        strictUpdates = settings.strictUpdates,
        detectYields = settings.detectYields,
        slowCopyWarned = {},
        loweredWarned = {},
        writeRates = {},
        collectors = {},
        listeners = {},
        binders = {},
        allowHooks = {},
        origins = {},
        moved = {},
        withins = 0,
        withinWaiters = {},
        reloads = {},
        raise = services.report.fail,
    }
    -- Weak keys: the thread of a grant stopped where it yielded is forgotten with it.
    setmetatable(context.origins, LibraryFormat.WEAK_KEYS)
    -- Weak keys: an ended session nothing holds any more is forgotten.
    setmetatable(context.writeRates, LibraryFormat.WEAK_KEYS)
    services.server.bindToClose(function()
        closeSessions(context)
    end)
    local restartScheduled = services.server.restartScheduled
    if restartScheduled ~= nil then
        restartScheduled(function(restartAt: number)
            restartSessions(context, restartAt)
        end)
    end

    local function keyOf(handle: { key: string }): string
        if context.slices.slices[handle.key] == nil then
            error(`the slice "{handle.key}" was not declared on this instance`, 0)
        end
        return handle.key
    end

    local function slice<T>(definition: PlayerDataTypes.SliceDefinition<T>): Slice<T>
        local label = `the slice "{tostring(definition.key)}"`
        local fields = asTable(definition)
        if fields ~= nil and (fields.totals ~= nil or fields.uniques ~= nil) then
            -- Luau lets the extra field through a table literal: the moves of value would be lost.
            error(`{label} declares totals or uniques in its definition: declare them on its handle (A16)`, 0)
        end
        checkNames("slice", definition, label)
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
        -- The writing mode of an operation is resolved over its slice's (design 18.1).
        local function writesOf(operationDefinition: unknown): ControlTypes.Writes
            return resolveOptions(
                config,
                definition,
                operationDefinition,
                environment,
                warnedOptions,
                services.report.warn
            ).writes
        end
        return createSliceHandle(context, entry, definition.default, writesOf)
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

    local function apply<A, R>(id: Id, handle: Operation<A, R>, args: A): Result<R>
        local outcome, results =
            applyAll(context, { { kind = "operation", id = id, operation = handle.name, args = args } })
        if outcome.ok then
            -- The second result of the `run` this handle was declared with: an R.
            return { ok = true, value = (results[1] :: unknown) :: R }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
    end

    local function step<A, R>(id: Id, handle: Operation<A, R>, args: A): PlayerDataTypes.Step
        return { kind = "operation", id = id, operation = handle.name, args = args }
    end

    local function edit<T>(id: Id, handle: Slice<T>, change: (data: T) -> T?): PlayerDataTypes.Step
        -- The edit is given values of its own slice, which are T, as in `Slice.update`.
        local erased = (change :: unknown) :: (data: unknown) -> unknown
        return { kind = "update", id = id, slice = keyOf(handle), edit = erased }
    end

    local function applySteps(steps: { PlayerDataTypes.Step }): Result<{ unknown }>
        local outcome, results = applyAll(context, steps)
        if outcome.ok then
            return { ok = true, value = results }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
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
        recordMigration = recordMigration,
        read = read,
        apply = apply,
        step = step,
        edit = edit,
        applyAll = applySteps,
        canMoveValue = function(id: Id): boolean
            local session = context.held[id]
            return session ~= nil and moveRefusal(context, session, nil) == nil
        end,
        saveAsync = saveAsync,
        loadAsync = loadAsync,
        releaseAsync = releaseAsync,
        viewAsync = createViews(context),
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
        allow = function(hook: PlayerDataTypes.AllowHook): PlayerDataTypes.Cleanup
            return addAllowHook(context, hook)
        end,
        setDebug = function(on: boolean)
            context.debug = on
            context.settings.debug = on
        end,
        signals = context.signals,
        nameOf = function(id: Id)
            return nameRecord(context.naming, id, isStudio)
        end,
        checkManifestAsync = function()
            return checkManifest(services, context.naming, isStudio, config.acknowledgedReset)
        end,
        host = createHost(context),
    }
end

return createPlayerData
