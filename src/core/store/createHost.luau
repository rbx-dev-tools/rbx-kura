-- What a module is built on (design 11.1): the one interface between the core and every plug-in.
-- A module registers a plug-in, which the core calls at the points `PlayerDataTypes.Plugin`
-- lists, and reaches the sessions of this server through their handles: their zones in memory,
-- their operations by name, their lease, their saves.
--
-- A handle names one session and never an id, and it is one table per session: a call made with
-- the handle of a session that ended finds nothing, whatever holds the record now.
local NamingTypes = require("../naming/NamingTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordFormat = require("../record/RecordFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local applyNamed = require("./applyNamed")
local exitRefusal = require("../session/exitRefusal")
local locateRecord = require("../naming/locateRecord")
local logStep = require("../report/logStep")
local recordName = require("../naming/recordName")
local runGame = require("../../libraries/runGame")

type Handle = PlayerDataTypes.Session

local function createHost(context: SessionTypes.Context): PlayerDataTypes.Host
    local services = context.services
    local isStudio = services.server.isStudio

    local function sessionBy(handle: Handle): SessionTypes.Session?
        local session = context.acquired[handle.sessionId]
        if session ~= nil and session.handle == handle then
            return session
        end
        return nil
    end

    local function register(plugin: PlayerDataTypes.Plugin)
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
        recordOf = function(id: PlayerDataTypes.Id): string
            return recordName(context.naming, id, isStudio)
        end,
        locate = locate,
        sessionOf = sessionOf,
        isHeld = function(handle: Handle): boolean
            return sessionBy(handle) ~= nil
        end,
        exitsOpen = function(handle: Handle): boolean
            local session = sessionBy(handle)
            return session ~= nil and exitRefusal(context, session, nil) == nil
        end,
        ended = function(listener: (session: Handle) -> ()): PlayerDataTypes.Cleanup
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
            end
        end,
        apply = function(handle: Handle, operation: string, args: unknown, counterpart: string?): PlayerDataTypes.Moved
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
            return applyNamed(context, session, operation, args, counterpart)
        end,
        save = function(handle: Handle): PlayerDataTypes.SaveOutcome
            local session = sessionBy(handle)
            local lane = if session ~= nil then session.lane else nil
            if lane == nil then
                return "NotOwned"
            end
            -- The lane takes the snapshot when the call it starts or queues leaves: after this.
            return lane.ask("save").await().outcome
        end,
        allow = function(handle: Handle, channel: string): PlayerDataTypes.Reason?
            for _, plugin in context.plugins do
                local allow = plugin.allow
                if allow ~= nil then
                    -- A hook that throws or yields is reported and refuses nothing it did not decide
                    -- (A12, A14).
                    local reason: PlayerDataTypes.Reason? = nil
                    local failure = runGame(context.detectYields, function()
                        reason = allow(handle, channel)
                    end)
                    if failure ~= nil then
                        local how = if failure.kind == "Yielded" then "yielded" else "raised"
                        context.raise(`allow of the plug-in "{plugin.name}" {how}: {failure.traceback}`)
                    elseif type(reason) == "string" then
                        return reason
                    elseif reason ~= nil and reason ~= false then
                        -- Not a reason: a hook that answers `true` or a table refuses nothing, and says so.
                        context.raise(`a hook answered {tostring(reason)}, which is not a reason: ignored`)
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
