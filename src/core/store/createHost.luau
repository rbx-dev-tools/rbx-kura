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
local SessionTypes = require("../session/SessionTypes")
local StoreFormat = require("./StoreFormat")
local applyNamed = require("./applyNamed")
local exitRefusal = require("../session/exitRefusal")
local locateRecord = require("../naming/locateRecord")
local recordName = require("../naming/recordName")
local trySteps = require("./trySteps")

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
        supports = function(hook: string): boolean
            return StoreFormat.PLUGIN_HOOKS[hook] == true
        end,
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
        steps = function(
            handle: Handle,
            steps: { PlayerDataTypes.NamedStep },
            mode: PlayerDataTypes.StepsMode,
            counterpart: string?,
            by: PlayerDataTypes.Plugin?
        ): PlayerDataTypes.Tried
            local session = sessionBy(handle)
            if session == nil then
                return { ok = false, reason = "NotLoaded", slices = {} }
            end
            -- The plug-in is known by the table it registered, which only its module holds: any
            -- other value names nobody, and decided steps are then refused.
            local owner = if by ~= nil and table.find(context.plugins, by) ~= nil then by else nil
            return trySteps(context, session, steps, mode, counterpart, owner)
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
        allow = function(handle: Handle, channel: string): string?
            for _, plugin in context.plugins do
                local allow = plugin.allow
                local reason = if allow ~= nil then allow(handle, channel) else nil
                if reason ~= nil then
                    return reason
                end
            end
            return nil
        end,
        closing = function(): boolean
            return context.closing
        end,
    }
end

return createHost
