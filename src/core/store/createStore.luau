-- Builds one instance of the library over the services of its options (design 3, 9): its registry
-- of slices and operations, its sessions, its signals. Two instances share nothing, and no module
-- has state at require time. Everything comes in as a port: the services given, or, when none is,
-- the ones `createRobloxServices` builds over the engine the script runs on (design 3.1).
--
-- The registries keep declarations with their types erased, so one table holds the slices of
-- every feature. A slice comes back as its typed handle (`createSliceHandle`), which carries the
-- calls that take a function of its data; the calls below give each value its type back from the
-- handle they are given. Every cast in this file is that one step, and each value that comes back
-- was checked at run time against the declaration its handle came from.
local ControlTypes = require("../control/ControlTypes")
local KuraTypes = require("../../KuraTypes")
local LibraryFormat = require("../../libraries/LibraryFormat")
local NamingFormat = require("../naming/NamingFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local addAllowHook = require("./addAllowHook")
local addRemovable = require("../../libraries/addRemovable")
local answerLoadRefused = require("../session/answerLoadRefused")
local applyAll = require("./applyAll")
local buildName = require("../naming/buildName")
local callerSite = require("../../libraries/callerSite")
local checkDerivedNames = require("../naming/checkDerivedNames")
local checkManifest = require("../naming/checkManifest")
local checkNames = require("../control/checkNames")
local checkSliceKind = require("./checkSliceKind")
local closeSessions = require("../session/closeSessions")
local createAdminApi = require("./createAdminApi")
local createBudget = require("../budget/createBudget")
local createHealth = require("../health/createHealth")
local createHost = require("./createHost")
local createNoAccessCheck = require("../services/createNoAccessCheck")
local createPlayerHandle = require("./createPlayerHandle")
local createRecordsApi = require("../records/createRecordsApi")
local createRecordsPlugin = require("../records/createRecordsPlugin")
local createRobloxServices = require("../services/createRobloxServices")
local createSignals = require("./createSignals")
local createSliceHandle = require("./createSliceHandle")
local createStoragePort = require("../services/createStoragePort")
local createToolsApi = require("../tools/createToolsApi")
local createViews = require("../view/createViews")
local declareRetired = require("../slices/declareRetired")
local declareSlice = require("../slices/declareSlice")
local findReconcileTrap = require("../slices/findReconcileTrap")
local forcedSaveRefused = require("../session/forcedSaveRefused")
local loadRefusal = require("../records/loadRefusal")
local loadSession = require("../session/loadSession")
local modeTransforms = require("../session/modeTransforms")
local moveRefusal = require("../session/moveRefusal")
local nameRecord = require("../naming/nameRecord")
local observe = require("./observe")
local readEnvironment = require("../control/readEnvironment")
local recordState = require("../session/recordState")
local releaseOwned = require("../records/releaseOwned")
local resolveContext = require("../naming/resolveContext")
local resolveKinds = require("../records/resolveKinds")
local resolveOptions = require("../control/resolveOptions")
local restartSessions = require("../session/restartSessions")
local saveInfoOf = require("../session/saveInfoOf")
local schemaOf = require("../slices/schemaOf")
local sessionInfo = require("../session/sessionInfo")
local sessionTimes = require("../session/sessionTimes")
local startRelease = require("../session/startRelease")
local teleportSession = require("../session/teleportSession")
local userIdOf = require("./userIdOf")
local waitForLoadAsync = require("../session/waitForLoad")

type Id = KuraTypes.Id
type Slice<T> = KuraTypes.Slice<T>
type Operation<A, R> = KuraTypes.Operation<A, R>
type Result<R> = KuraTypes.Result<R>

local function createStore(config: KuraTypes.Config): KuraTypes.Store
    checkNames("instance", config, "createStore")
    local services: ServiceTypes.Services = config.services or createRobloxServices()
    local isStudio = services.server.isStudio
    local environment: ControlTypes.Environment = readEnvironment(services.server)
    local warnedOptions: { [string]: boolean } = {}
    local settings = resolveOptions(config, nil, nil, environment, warnedOptions, services.report.warn)
    if settings.freshOnJoin and settings.mode == "unlocked" then
        error("freshOnJoin needs the session mode: an unlocked instance has no load that takes a record (C3)", 0)
    end
    local naming = resolveContext(config.storeName, config.testers, config.acknowledgedReset, config.storeNames)
    local kinds = resolveKinds(config.kinds)
    -- Every store name the instance derives, checked at once with its longest form (N3), before
    -- any request: a name too long fails here, never at the first quarantine or the first slot.
    checkDerivedNames(naming, kinds ~= nil)
    -- The storage is chosen once, before any load (A18): every call of the instance, and of the
    -- modules built on its host, goes through this port. The services the game gave are left as
    -- they are; the budget they share between instances (`writes`) is the same table.
    local storage = createStoragePort(
        services,
        settings.storage,
        environment,
        buildName(naming, NamingFormat.MANIFEST_KIND, nil, isStudio)
    )
    local stored: ServiceTypes.Services = table.clone(services)
    stored.dataStores = storage.dataStores
    local context: SessionTypes.Context = {
        noAccess = createNoAccessCheck(environment, services.report.warn),
        services = stored,
        budget = createBudget(services, settings.budgetReserve),
        naming = naming,
        slices = {
            slices = {},
            order = {},
            encodeJson = if services.json then services.json.encode else nil,
            detectYields = settings.detectYields,
            rollout = settings.rollout,
            unknownSlices = settings.unknownSlices,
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
        times = sessionTimes(settings.renewSeconds),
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
        saveHooks = {},
        listeners = {},
        binders = {},
        allowHooks = {},
        origins = {},
        moved = {},
        withins = 0,
        withinWaiters = {},
        reloads = {},
        loadWaits = {},
        raise = services.report.fail,
    }
    -- The kinds of records beyond the profile and the world (N7): their plug-in owns the index
    -- and the members zones, and registers before any slice so a slice cannot take their names.
    context.kinds = kinds
    -- The health of the data stores (A32): held while the budget keeps the saves that carry
    -- changes back, and counted at each move for the alerts (X3).
    context.health = createHealth(services.clocks.clock, services.tasks.delay, function(): boolean
        return context.budget.waitFor("changed") > 0
    end, function(health: KuraTypes.Health)
        services.report.count(`health.{health}`, 1)
        context.signals.healthChanged.fire(health)
    end)
    local host = createHost(context)
    context.registerPlugin = host.register
    if context.kinds ~= nil then
        context.recordsBusy = {}
        host.register(createRecordsPlugin(context))
    end
    local records = createRecordsApi(context)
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

    local function slice<T>(definition: KuraTypes.SliceDefinition<T>): Slice<T>
        local label = `the slice "{tostring(definition.key)}"`
        checkNames("slice", definition, label)
        if context.mode == "unlocked" and definition.valuables ~= nil then
            -- No lease keeps a move of value behind an unlocked record (C3).
            error(`{label} declares valuables: an unlocked instance holds none (C3)`, 0)
        end
        checkSliceKind(context.kinds, definition.kind, label)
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
        local trap = if entry.reconcile then findReconcileTrap(entry.default) else nil
        if trap ~= nil then
            services.report.warn(
                `{label} sets reconcile, and its default holds "{trap}", which a load would fill again after the player lost part of it: keep it empty in the default and grant at the first visit (info(id).isNew), or put it in a slice without reconcile (A2)`
            )
        end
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

    local function read<T>(id: Id, handle: Slice<T>): T?
        local session = context.held[id]
        if session == nil then
            return nil
        end
        -- The value of this slice passed the declaration the handle came from: it is a T.
        return (session.data[keyOf(handle)] :: unknown) :: T?
    end

    local function apply<A, R, T>(id: Id, handle: KuraTypes.Operation<A, R, T>, args: A): KuraTypes.ApplyResult<R, T>
        local outcome, results, data =
            applyAll(context, { { kind = "operation", id = id, operation = handle.name, args = args } })
        if outcome.ok then
            -- The second result of the `run` this handle was declared with, an R, and the value of
            -- its slice, checked against the declaration the handle came from, a T (A22).
            return { ok = true, value = (results[1] :: unknown) :: R, data = (data[1] :: unknown) :: T }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail }
    end

    local function step<A, R>(id: Id, handle: Operation<A, R>, args: A): KuraTypes.Step
        return { kind = "operation", id = id, operation = handle.name, args = args }
    end

    local function edit<T>(id: Id, handle: Slice<T>, change: (data: T) -> T?): KuraTypes.Step
        -- The edit is given values of its own slice, which are T, as in `Slice.update`.
        local erased = (change :: unknown) :: (data: unknown) -> unknown
        return { kind = "update", id = id, slice = keyOf(handle), edit = erased }
    end

    local function applySteps(steps: { KuraTypes.Step }): KuraTypes.StepsResult
        local outcome, results, data = applyAll(context, steps)
        if outcome.ok then
            return { ok = true, value = results, data = data }
        end
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail, step = outcome.step }
    end

    local function saveAsync(id: Id): KuraTypes.SaveOutcome
        local session = context.held[id]
        local lane = if session then session.lane else nil
        if lane == nil then
            return "NotOwned"
        end
        if session ~= nil and forcedSaveRefused(context, session) then
            -- Nothing was sent: the next periodic save carries the changes (E6).
            return "Failed"
        end
        return lane.ask("save").awaitAsync().outcome
    end

    local function loadAsync(id: Id, cancelled: (() -> boolean)?, mode: KuraTypes.LoadMode?): Result<KuraTypes.Session>
        local refused: KuraTypes.Reason? = loadRefusal(context, id, mode or "ask")
        if refused ~= nil then
            answerLoadRefused(context, id, refused, false)
            return { ok = false, reason = refused }
        end
        local session, reason: KuraTypes.Reason?, detail: string? = loadSession(context, id, cancelled, mode or "ask")
        if session == nil then
            answerLoadRefused(context, id, reason or "Cancelled", cancelled ~= nil and cancelled(), detail)
            return { ok = false, reason = reason or "Cancelled", detail = detail }
        end
        return { ok = true, value = session.handle }
    end

    local function releaseAsync(handle: KuraTypes.Session, given: KuraTypes.GameReleaseReason?): KuraTypes.SaveOutcome
        local reason: KuraTypes.GameReleaseReason = given or "Released"
        if reason ~= "Left" and reason ~= "Released" then
            -- The other reasons are the library's own: a game that passes one is told at once.
            error(`releaseAsync: the reason must be "Left" or "Released", got {tostring(reason)}`, 2)
        end
        local session = context.held[handle.id]
        if session == nil or session.sessionId ~= handle.sessionId then
            -- That session ended already: a release takes the session, never the id.
            return "NotOwned"
        end
        local userId = handle.id
        if context.kinds ~= nil and type(userId) == "number" then
            -- A profile goes last: its slots and member records are released first (N7).
            releaseOwned(context, userId, reason)
            if context.held[handle.id] ~= session then
                return session.endOutcome
            end
        end
        local release = startRelease(context, session, reason)
        if release == nil then
            return session.endOutcome
        end
        return release.awaitAsync().outcome
    end

    local admin = createAdminApi(context, saveAsync)
    local tools = createToolsApi(context)

    local instance: KuraTypes.Store
    instance = {
        slice = slice,
        retiredSlice = function(definition: KuraTypes.RetiredSliceDefinition)
            checkSliceKind(context.kinds, definition.kind, `the retired slice "{tostring(definition.key)}"`)
            declareRetired(context.slices, definition, callerSite())
        end,
        schema = function(): KuraTypes.Schema
            return schemaOf(context.slices)
        end,
        read = read,
        apply = apply,
        step = step,
        edit = edit,
        applyAll = applySteps,
        forPlayer = function(player: unknown): KuraTypes.PlayerHandle
            return createPlayerHandle(instance, userIdOf(player))
        end,
        canMoveValue = function(id: Id): boolean
            local session = context.held[id]
            return session ~= nil and moveRefusal(context, session, nil) == nil
        end,
        closing = function(): boolean
            return context.closing
        end,
        saveAsync = saveAsync,
        loadAsync = loadAsync,
        releaseAsync = releaseAsync,
        viewAsync = createViews(context),
        teleportAsync = function(id: Id, send: () -> (), cancelled: (() -> boolean)?): Result<nil>
            if
                context.kinds ~= nil
                and type(id) == "number"
                and context.held[id] ~= nil
                and not releaseOwned(context, id, "Teleported")
            then
                -- A slot or a member record of the player did not save: nobody is sent (N7).
                return { ok = false, reason = "SaveFailed" }
            end
            return teleportSession(context, id, send, cancelled)
        end,
        waitForLoadAsync = function(id: Id, maxSeconds: number?): Result<KuraTypes.Session>
            return waitForLoadAsync(context, id, maxSeconds)
        end,
        sessionOf = function(id: Id): KuraTypes.Session?
            local session = context.held[id]
            return if session ~= nil then session.handle else nil
        end,
        state = function(id: Id): (KuraTypes.RecordState, KuraTypes.LoadPhase?)
            return recordState(context, id)
        end,
        info = function(id: Id): KuraTypes.RecordInfo?
            local session = context.held[id]
            return if session ~= nil then sessionInfo(session) else nil
        end,
        observe = function(bind: (id: Id) -> KuraTypes.Cleanup?): KuraTypes.Cleanup
            return observe(context, bind)
        end,
        allow = function(hook: KuraTypes.AllowHook): KuraTypes.Cleanup
            return addAllowHook(context, hook)
        end,
        beforeSave = function(hook: (id: Id, last: boolean, reason: KuraTypes.EndReason?) -> ()): KuraTypes.Cleanup
            return addRemovable(context.saveHooks, hook)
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
            return checkManifest(stored, context.naming, environment, config.acknowledgedReset, context.noAccess)
        end,
        host = host,
        storage = storage.state,
        health = function(): KuraTypes.Health
            local health = context.health
            return if health ~= nil then health.state() else "Healthy"
        end,
        saveInfo = function(id: Id): KuraTypes.SaveInfo?
            return saveInfoOf(context, id)
        end,
        createRecordAsync = records.createRecordAsync,
        deleteRecordAsync = records.deleteRecordAsync,
        resetAsync = admin.resetAsync,
        eraseAsync = admin.eraseAsync,
        readQuarantineAsync = admin.readQuarantineAsync,
        repairCorruptAsync = admin.repairCorruptAsync,
        exportAsync = tools.exportAsync,
        listVersionsAsync = tools.listVersionsAsync,
        restoreAsync = tools.restoreAsync,
        listRecords = records.listRecords,
        listMembers = records.listMembers,
        idOf = records.idOf,
        subjectOf = records.subjectOf,
    }
    return instance
end

return createStore
