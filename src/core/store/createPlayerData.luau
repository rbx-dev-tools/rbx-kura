-- Builds one instance of the library over the services it is given (design 3, 9): its registry of
-- slices and operations, its sessions, its signals. Two instances share nothing, and no module
-- has state at require time. The core names no Roblox global: everything comes in as a port.
--
-- The registries keep declarations with their types erased, so one table holds the slices of
-- every feature. The functions below give each call its types back from the handle it is given:
-- `Slice<T>` and `Operation<A, R>`. Every cast in this file is that one step, in one direction or
-- the other, and each value that comes back was checked at run time against the declaration its
-- handle came from.
local OperationTypes = require("../operations/OperationTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local StoreTypes = require("./StoreTypes")
local addToList = require("../../libraries/addToList")
local applyAll = require("./applyAll")
local closeSessions = require("../session/closeSessions")
local createHost = require("./createHost")
local createSignals = require("./createSignals")
local declareOperation = require("../operations/declareOperation")
local declareRecordMigration = require("../slices/declareRecordMigration")
local declareSlice = require("../slices/declareSlice")
local exitRefusal = require("../session/exitRefusal")
local loadSession = require("../session/loadSession")
local nameRecord = require("../naming/nameRecord")
local observe = require("./observe")
local resolveContext = require("../naming/resolveContext")
local startRelease = require("../session/startRelease")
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
    local context: SessionTypes.Context = {
        services = services,
        naming = resolveContext({
            game = config.game,
            dataVersion = config.dataVersion,
            environment = config.environment,
            place = config.place,
            testRun = config.testRun,
        }, isStudio),
        slices = { slices = {}, order = {} },
        operations = {},
        signals = createSignals(services.report.fail),
        sessions = {},
        held = {},
        acquired = {},
        plugins = {},
        endListeners = {},
        loads = 0,
        closing = false,
        closeStart = nil,
        freshReadBeforeWrite = if config.freshReadBeforeWrite ~= nil
            then config.freshReadBeforeWrite
            else SessionFormat.FRESH_READ_BEFORE_WRITE,
        freezeValues = if config.freezeValues ~= nil then config.freezeValues else isStudio,
        strictUpdates = if config.strictUpdates ~= nil then config.strictUpdates else isStudio,
        -- Forced on in Studio (C4): turning it off there is ignored, with the warning below.
        validateEveryWrite = isStudio or config.validateEveryWrite == true,
        collectors = {},
        listeners = {},
        binders = {},
        raise = services.report.fail,
    }
    if isStudio and config.validateEveryWrite == false then
        services.report.warn("validateEveryWrite stays on in Studio: the option is ignored there")
    end
    services.server.bindToClose(function()
        closeSessions(context)
    end)

    local function keyOf(handle: { key: string }): string
        if context.slices.slices[handle.key] == nil then
            error(`the slice "{handle.key}" was not declared on this instance`, 0)
        end
        return handle.key
    end

    local function slice<T>(definition: PlayerDataTypes.SliceDefinition<T>): Slice<T>
        -- T is erased for the registry.
        local erased: SliceTypes.Definition = (definition :: unknown) :: SliceTypes.Definition
        local entry = declareSlice(context.slices, erased)
        local handle: Slice<T> = { key = entry.key, default = definition.default }
        return handle
    end

    local function operation<T, A, R>(definition: PlayerDataTypes.OperationDefinition<T, A, R>): Operation<A, R>
        local erased: OperationTypes.Definition = {
            name = definition.name,
            slice = keyOf(definition.slice),
            -- T, A and R are erased for the registry.
            run = (definition.run :: unknown) :: OperationTypes.Run,
            category = definition.category,
            once = (definition.once :: unknown) :: OperationTypes.Once?,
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
        return lane.ask("save").await().outcome
    end

    local function loadAsync(id: Id, cancelled: (() -> boolean)?): Result<PlayerDataTypes.Session>
        local session, reason = loadSession(context, id, cancelled)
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
        observe = function(bind: (id: Id) -> PlayerDataTypes.Cleanup?): PlayerDataTypes.Cleanup
            return observe(context, bind)
        end,
        changed = changed,
        beforeSave = beforeSave,
        signals = context.signals,
        nameOf = function(id: Id)
            return nameRecord(context.naming, id, isStudio)
        end,
        host = createHost(context),
    }
end

return createPlayerData
