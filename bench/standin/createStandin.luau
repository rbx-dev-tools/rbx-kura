-- The stand-in host of one simulated server: what the transfers module asks of the core
-- (`InboxTypes.Host`), on the bench's fake data stores. See `StandinTypes` for what it is and is
-- not. A number is a player ("player/u<id>"), a string another kind of record ("world/w<id>").
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local LibraryTypes = require("../../src/libraries/LibraryTypes")
local StandinFormat = require("./StandinFormat")
local StandinTypes = require("./StandinTypes")
local WorldTypes = require("../sim/WorldTypes")
local createStandinServices = require("./createStandinServices")
local standinApply = require("./standinApply")
local standinExitRefusal = require("./standinExitRefusal")
local standinLoad = require("./standinLoad")
local standinRelease = require("./standinRelease")
local standinSave = require("./standinSave")
local standinSteps = require("./standinSteps")

local PLAYER_PREFIX, WORLD_PREFIX = "player/u", "world/w"

local function recordOf(id: InboxTypes.Id): string
    if type(id) == "number" then
        return PLAYER_PREFIX .. string.format("%d", id)
    end
    return WORLD_PREFIX .. id
end

local function locate(record: string): InboxTypes.Place?
    if string.sub(record, 1, #PLAYER_PREFIX) == PLAYER_PREFIX then
        return { store = StandinFormat.PLAYER_STORE, key = "u" .. string.sub(record, #PLAYER_PREFIX + 1) }
    elseif string.sub(record, 1, #WORLD_PREFIX) == WORLD_PREFIX then
        return { store = StandinFormat.WORLD_STORE, key = "w" .. string.sub(record, #WORLD_PREFIX + 1) }
    end
    return nil
end

local function createStandin(server: WorldTypes.Server, world: WorldTypes.World): StandinTypes.Standin
    local counters: { [string]: number } = {}
    local warnings: { string } = {}
    local services = createStandinServices(server, world, counters, warnings)
    local context: StandinTypes.Context = {
        server = server,
        world = world,
        services = services,
        plugins = {},
        slices = {},
        operations = {},
        sessions = {},
        byRecord = {},
        endListeners = {},
        loads = 0,
    }

    local function memoryOf(session: InboxTypes.Session): StandinTypes.Memory?
        return context.sessions[session.sessionId]
    end

    local function heldBy(id: InboxTypes.Id): StandinTypes.Memory?
        local memory = context.byRecord[recordOf(id)]
        if memory ~= nil and memory.state == "Held" then
            return memory
        end
        return nil
    end

    local function refused(reason: string): InboxTypes.Applied
        return { ok = false, reason = reason, deltas = {}, uniquesIn = {}, uniquesOut = {} }
    end

    local host: InboxTypes.Host = {
        services = services,
        strict = true,
        register = function(plugin: InboxTypes.Plugin)
            table.insert(context.plugins, plugin)
        end,
        recordOf = recordOf,
        locate = locate,
        sessionOf = function(record: string): InboxTypes.Session?
            local memory = context.byRecord[record]
            if memory ~= nil and memory.state == "Held" then
                return memory.session
            end
            return nil
        end,
        isHeld = function(session: InboxTypes.Session): boolean
            return memoryOf(session) ~= nil
        end,
        exitsOpen = function(session: InboxTypes.Session): boolean
            local memory = memoryOf(session)
            return memory ~= nil and standinExitRefusal(context, memory, nil) == nil
        end,
        ended = function(listener: (session: InboxTypes.Session) -> ()): LibraryTypes.Cleanup
            table.insert(context.endListeners, listener)
            return function()
                local index = table.find(context.endListeners, listener)
                if index ~= nil then
                    table.remove(context.endListeners, index)
                end
            end
        end,
        zone = function(session: InboxTypes.Session, name: string): unknown
            local memory = memoryOf(session)
            return if memory ~= nil then memory.zones[name] else nil
        end,
        setZone = function(session: InboxTypes.Session, name: string, value: unknown)
            local memory = memoryOf(session)
            if memory ~= nil then
                memory.zones[name] = value
            end
        end,
        apply = function(session: InboxTypes.Session, operation: string, args: unknown, _: string?): InboxTypes.Applied
            local memory = memoryOf(session)
            if memory == nil then
                return refused("NotLoaded")
            end
            return standinApply(context, memory, operation, args)
        end,
        save = function(session: InboxTypes.Session): InboxTypes.SaveOutcome
            local memory = memoryOf(session)
            if memory == nil then
                return "NotOwned"
            end
            return standinSave(context, memory, false)
        end,
    }

    return {
        host = host,
        services = services,
        counters = counters,
        warnings = warnings,
        slice = function(definition: StandinTypes.SliceDefinition)
            context.slices[definition.key] = definition
        end,
        operation = function(definition: StandinTypes.OperationDefinition): InboxTypes.OperationRef
            if context.slices[definition.slice] == nil then
                error(`the operation "{definition.name}" names a slice that is not declared`, 0)
            end
            context.operations[definition.name] = definition
            return { name = definition.name }
        end,
        load = function(id: InboxTypes.Id): InboxTypes.Session?
            local record = recordOf(id)
            local place = locate(record)
            if place == nil then
                return nil
            end
            return standinLoad(context, id, record, place)
        end,
        release = function(session: InboxTypes.Session): InboxTypes.SaveOutcome
            local memory = memoryOf(session)
            if memory == nil then
                return "NotOwned"
            end
            return standinRelease(context, memory)
        end,
        save = host.save,
        steps = function(
            session: InboxTypes.Session,
            steps: { StandinTypes.Step },
            commit: boolean
        ): StandinTypes.Tried
            local memory = memoryOf(session)
            if memory == nil then
                return { ok = false, reason = "NotLoaded", slices = {} }
            end
            return standinSteps(context, memory, steps, commit)
        end,
        read = function(id: InboxTypes.Id, slice: string): unknown
            local memory = heldBy(id)
            return if memory ~= nil then memory.data[slice] else nil
        end,
        apply = function(id: InboxTypes.Id, operation: string, args: unknown): InboxTypes.Applied
            local memory = heldBy(id)
            if memory == nil then
                return refused("NotLoaded")
            end
            return standinApply(context, memory, operation, args)
        end,
        exitsOpen = function(id: InboxTypes.Id): boolean
            local memory = heldBy(id)
            return memory ~= nil and standinExitRefusal(context, memory, nil) == nil
        end,
    }
end

return createStandin
