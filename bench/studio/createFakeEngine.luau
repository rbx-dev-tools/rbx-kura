-- An engine for the specs of the Studio layer: the servers of a memory world, marked as Studio,
-- with players the spec makes join and leave. It is what `place/robloxEngine.luau` is to a real
-- playtest, so the scenarios run in Lune exactly as their phases run on the playtest server.
-- `name` names its servers, so two engines over one world stand for the servers of two places.
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local StudioTypes = require("./StudioTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

local PLACES = { 1234567890, 1234567891 }

local function createFakeEngine(world: TestingTypes.MemoryWorld, name: string): StudioTypes.FakeEngine
    local present: { number } = {}
    local watchers: { (userId: number, left: (onLeft: () -> ()) -> ()) -> () } = {}
    local leaving: { [number]: { () -> () } } = {}
    local shown: { [number]: number } = {}
    local lines: { string } = {}
    local joinData: { [number]: StudioTypes.TeleportNote } = {}
    local joinWatchers: { (userId: number, data: unknown) -> () } = {}
    local teleported: { { placeId: number, userId: number, data: StudioTypes.TeleportNote } } = {}
    local servers = 0
    local first: ServiceTypes.Services? = nil

    local function arrive(userId: number, joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ())
        joined(userId, function(onLeft: () -> ())
            local list = leaving[userId] or {}
            table.insert(list, onLeft)
            leaving[userId] = list
        end)
    end

    local function leave(userId: number)
        local at = table.find(present, userId)
        if at ~= nil then
            table.remove(present, at)
        end
        -- In a thread of its own, as `createRobloxServices` does: a release yields.
        local callbacks = leaving[userId]
        leaving[userId] = nil
        local services = first
        if callbacks ~= nil and services ~= nil then
            for _, onLeft in callbacks do
                services.tasks.spawn(onLeft)
            end
        end
    end

    local players: ServiceTypes.PlayersPort = {
        observe = function(joined)
            table.insert(watchers, joined)
            for _, userId in table.clone(present) do
                arrive(userId, joined)
            end
            return function() end
        end,
        kick = function(userId: number)
            local at = table.find(present, userId)
            if at ~= nil then
                table.remove(present, at)
            end
        end,
    }

    local engine: StudioTypes.Engine = {
        makeServices = function(): ServiceTypes.Services
            servers += 1
            local services = world.server(`{name}-{servers}`)
            services.server.isStudio = true
            services.players = players
            if first == nil then
                first = services
            end
            return services
        end,
        reachDataStores = function(): (boolean, string)
            return true, ""
        end,
        playerIds = function(): { number }
            return table.clone(present)
        end,
        publish = function(userId: number, _stat: string, value: number)
            shown[userId] = value
        end,
        bindToClose = function(callback: () -> ())
            if first ~= nil then
                first.server.bindToClose(callback)
            end
        end,
        report = function(line: string)
            table.insert(lines, line)
        end,
        setSink = function() end,
        placeIds = function(): { number }
            return table.clone(PLACES)
        end,
        listStores = function(): { string }
            return {}
        end,
        listKeys = function(): { string }
            return {}
        end,
        removeKey = function() end,
        budgets = function(): { [string]: number }
            return {}
        end,
        wallMillis = function(): number
            return if first ~= nil then first.clocks.clock() * 1000 else 0
        end,
        teleport = function(placeId: number, userId: number, data: StudioTypes.TeleportNote)
            if table.find(PLACES, placeId) == nil then
                error(`place {placeId} is not a place of this experience`, 0)
            end
            table.insert(teleported, { placeId = placeId, userId = userId, data = data })
            -- The player leaves this server, as a real teleport removes it.
            leave(userId)
        end,
        onTeleportFailed = function() end,
        onJoined = function(joined: (userId: number, data: unknown) -> ())
            table.insert(joinWatchers, joined)
            for _, userId in table.clone(present) do
                joined(userId, joinData[userId])
            end
        end,
        joinData = function(userId: number): unknown
            return joinData[userId]
        end,
    }

    return {
        engine = engine,
        join = function(userId: number, data: StudioTypes.TeleportNote?)
            table.insert(present, userId)
            if data ~= nil then
                joinData[userId] = data
            end
            for _, joined in watchers do
                arrive(userId, joined)
            end
            for _, joined in joinWatchers do
                joined(userId, data)
            end
        end,
        leave = leave,
        close = function()
            world.close(`{name}-1`)
        end,
        shown = shown,
        lines = lines,
        teleported = teleported,
    }
end

return createFakeEngine
