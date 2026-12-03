-- What a module is built on (design 11.1): the one interface between the core and every plug-in.
-- A module registers a plug-in, which the core calls at the points `KuraTypes.Plugin`
-- lists, and reaches the sessions of this server through their handles: their zones in memory,
-- their operations by name, their lease, their saves.
--
-- A handle names one session and never an id, and it is one table per session: a call made with
-- the handle of a session that ended finds nothing, whatever holds the record now.
local KuraTypes = require("../../KuraTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local NamingTypes = require("../naming/NamingTypes")
local ReasonFormat = require("./ReasonFormat")
local RecordFormat = require("../record/RecordFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreFormat = require("./StoreFormat")
local applyNamed = require("./applyNamed")
local askHook = require("../session/askHook")
local buildName = require("../naming/buildName")
local checkTargetId = require("../naming/checkTargetId")
local claimStoreName = require("../naming/claimStoreName")
local locateRecord = require("../naming/locateRecord")
local logStep = require("../report/logStep")
local markMoved = require("./markMoved")
local moveRefusal = require("../session/moveRefusal")
local recordName = require("../naming/recordName")
local runWithin = require("./runWithin")
local sealOrRefuse = require("../session/sealOrRefuse")
local trySteps = require("./trySteps")

type Handle = KuraTypes.Session

local function createHost(context: SessionTypes.Context): KuraTypes.Host
    local services = context.services
    local isStudio = services.server.isStudio
    -- The stores the modules named on this instance, name to kind (`claimStoreName`).
    local claimed: { [string]: string } = {}

    local function sessionBy(handle: Handle): SessionTypes.Session?
        local session = context.acquired[handle.sessionId]
        if session ~= nil and session.handle == handle then
            return session
        end
        return nil
    end

    local function register(plugin: KuraTypes.Plugin)
        if next(context.sessions) ~= nil then
            error(`the plug-in "{plugin.name}" must register before any record is loaded`, 0)
        end
        for _, other in context.plugins do
            if other.name == plugin.name then
                error(`the plug-in "{plugin.name}" is registered twice`, 0)
            end
            for _, zone in plugin.zones do
                if table.find(other.zones, zone) ~= nil then
                    error(`the zone "{zone}" of the plug-in "{plugin.name}" belongs to "{other.name}"`, 0)
                end
            end
        end
        for _, zone in plugin.zones do
            if RecordFormat.CORE_FIELDS[zone] ~= nil then
                error(`the plug-in "{plugin.name}" names the zone "{zone}", a field of the core`, 0)
            end
            if zone == RecordFormat.CLOCK_ZONE then
                error(`the plug-in "{plugin.name}" names the zone "{zone}", the clock of the core (A31)`, 0)
            elseif zone == RecordFormat.FRESH_ZONE then
                error(`the plug-in "{plugin.name}" names the zone "{zone}", the visit of the core (A34)`, 0)
            end
        end
        if #plugin.zones > 0 and plugin.merge == nil then
            error(`the plug-in "{plugin.name}" owns zones and has no merge`, 0)
        end
        if plugin.movesValue == true and context.mode == "unlocked" then
            error(`the plug-in "{plugin.name}" moves value: an unlocked instance holds none (C3)`, 0)
        end
        for _, zone in plugin.zones do
            if context.slices.slices[zone] ~= nil then
                error(
                    `the zone "{zone}" of the plug-in "{plugin.name}" is the key of the slice declared at `
                        .. `{context.slices.slices[zone].site or "?"} (A15)`,
                    0
                )
            end
        end
        if plugin.switchOn ~= nil then
            if context.slices.switchOn ~= nil then
                error(`the plug-in "{plugin.name}" answers the switches, and another plug-in already does`, 0)
            end
            context.slices.switchOn = plugin.switchOn
        end
        table.insert(context.plugins, plugin)
    end

    local function locate(record: string): NamingTypes.Name?
        return locateRecord(context.naming, record, isStudio)
    end

    local function sessionOf(record: string): Handle?
        local name = locate(record)
        local session = if name ~= nil then context.sessions[name.store .. "/" .. name.key] else nil
        if session ~= nil and session.state == "Held" and context.held[session.id] == session then
            return session.handle
        end
        return nil
    end

    return {
        services = services,
        strict = context.strictUpdates,
        register = register,
        sealDeclarations = function(what: string)
            sealOrRefuse(context, what)
        end,
        supports = function(hook: string): boolean
            return StoreFormat.PLUGIN_HOOKS[hook] == true
        end,
        checkTarget = function(id: unknown): string?
            return checkTargetId(id, isStudio)
        end,
        recordOf = function(id: KuraTypes.Id): string
            return recordName(context.naming, id, isStudio)
        end,
        locate = locate,
        nameStore = function(storeKind: string, subject: NamingTypes.Subject?): NamingTypes.Name
            return buildName(context.naming, storeKind, subject, isStudio)
        end,
        storeName = function(kind: string, chosen: string?): string
            return claimStoreName(context.naming, claimed, kind, chosen, isStudio)
        end,
        sessionOf = sessionOf,
        reloading = function(id: KuraTypes.Id): boolean
            return context.reloads[id] ~= nil
        end,
        isHeld = function(handle: Handle): boolean
            return sessionBy(handle) ~= nil
        end,
        canMoveValue = function(handle: Handle): boolean
            local session = sessionBy(handle)
            return session ~= nil and moveRefusal(context, session, nil) == nil
        end,
        ended = function(listener: (session: Handle) -> ()): KuraTypes.Cleanup
            table.insert(context.endListeners, listener)
            return function()
                local index = table.find(context.endListeners, listener)
                if index ~= nil then
                    table.remove(context.endListeners, index)
                end
            end
        end,
        zone = function(handle: Handle, name: string): unknown
            local session = sessionBy(handle)
            return if session ~= nil then session.zones[name] else nil
        end,
        setZone = function(handle: Handle, name: string, value: unknown)
            local session = sessionBy(handle)
            if session ~= nil then
                session.zones[name] = value
                markMoved(context)
            end
        end,
        apply = function(
            handle: Handle,
            operation: string,
            args: unknown,
            counterpart: string?,
            origin: KuraTypes.Origin
        ): KuraTypes.Moved
            local session = sessionBy(handle)
            if session == nil then
                return {
                    ok = false,
                    reason = "NotLoaded",
                    value = nil,
                    deltas = {},
                    uniquesIn = {},
                    uniquesOut = {},
                    balances = {},
                }
            end
            return applyNamed(context, session, operation, args, counterpart, origin)
        end,
        within = function(
            origin: KuraTypes.Origin,
            run: () -> (),
            settle: ((failure: LibraryTypes.Failure?, moved: boolean) -> ())?
        ): (LibraryTypes.Failure?, boolean)
            return runWithin(context, origin, run, settle)
        end,
        steps = function(
            handle: Handle,
            steps: { KuraTypes.NamedStep },
            mode: KuraTypes.StepsMode,
            counterpart: string?,
            by: KuraTypes.Plugin?
        ): KuraTypes.Tried
            local session = sessionBy(handle)
            if session == nil then
                return { ok = false, reason = "NotLoaded", slices = {} }
            end
            -- The plug-in is known by the table it registered, which only its module holds: any
            -- other value names nobody, and decided steps are then refused.
            local owner = if by ~= nil and table.find(context.plugins, by) ~= nil then by else nil
            return trySteps(context, session, steps, mode, counterpart, owner)
        end,
        saveAsync = function(handle: Handle): KuraTypes.SaveOutcome
            local session = sessionBy(handle)
            local lane = if session ~= nil then session.lane else nil
            if lane == nil then
                return "NotOwned"
            end
            -- The lane takes the snapshot when the call it starts or queues leaves: after this.
            return lane.ask("save").awaitAsync().outcome
        end,
        allow = function(handle: Handle, channel: string): KuraTypes.BlockReason?
            for _, plugin in context.plugins do
                local allow = plugin.allow
                if allow ~= nil then
                    -- A hook that throws or yields is reported and refuses nothing it did not decide
                    -- (A12, A14).
                    local given: KuraTypes.BlockReason? = nil
                    local answer = askHook(
                        context.detectYields,
                        context.raise,
                        `allow of the plug-in "{plugin.name}"`,
                        function(): KuraTypes.Reason?
                            given = allow(handle, channel)
                            return given
                        end,
                        ReasonFormat.BLOCK
                    )
                    if answer.reason ~= nil then
                        -- What the hook gave, which `askHook` found among its reasons.
                        return given
                    end
                end
            end
            return nil
        end,
        closing = function(): boolean
            return context.closing
        end,
        log = function(step: ServiceTypes.LogStep, handle: Handle?, fields: ServiceTypes.LogFields)
            if context.debug then
                logStep(context, step, if handle ~= nil then sessionBy(handle) else nil, fields)
            end
        end,
    }
end

return createHost
