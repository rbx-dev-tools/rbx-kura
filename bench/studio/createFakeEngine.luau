-- An engine for the specs of the Studio layer: the servers of a memory world, marked as Studio,
-- with players the spec makes join and leave. It is what `place/robloxEngine.luau` is to a real
-- playtest, so the scenarios run in Lune exactly as their phases run on the playtest server.
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local StudioTypes = require("./StudioTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

local function createFakeEngine(world: TestingTypes.MemoryWorld): StudioTypes.FakeEngine
    local present: { number } = {}
    local watchers: { (userId: number, left: (onLeft: () -> ()) -> ()) -> () } = {}
    local leaving: { [number]: { () -> () } } = {}
    local shown: { [number]: number } = {}
    local lines: { string } = {}
    local servers = 0
    local first: ServiceTypes.Services? = nil

    local function arrive(userId: number, joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ())
        joined(userId, function(onLeft: () -> ())
            local list = leaving[userId] or {}
            table.insert(list, onLeft)
            leaving[userId] = list
        end)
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
            local services = world.server(`studio-{servers}`)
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
            return { 1234567890 }
        end,
        listStores = function(): { string }
            return {}
        end,
        listKeys = function(): { string }
            return {}
        end,
        removeKey = function() end,
    }

    return {
        engine = engine,
        join = function(userId: number)
            table.insert(present, userId)
            for _, joined in watchers do
                arrive(userId, joined)
            end
        end,
        leave = function(userId: number)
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
        end,
        close = function()
            world.close("studio-1")
        end,
        shown = shown,
        lines = lines,
    }
end

return createFakeEngine
