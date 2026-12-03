-- The warning of a server that holds more records than its write budget can renew and release
-- (requirement E4, design 7.7): counted across the instances that share the server's budget, and
-- given once.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")

type Stage = {
    world: TestingTypes.MemoryWorld,
    players: KuraTypes.Store,
    worlds: KuraTypes.Store,
    setPlayers: (count: number) -> (),
}

-- Two instances over one server (one for players, one for worlds) whose budgets never run low.
local function stage(): Stage
    local world = createMemoryWorld()
    local services = world.server("job-a")
    local players = 0
    services.budget = {
        available = function(_: ServiceTypes.RequestType): number
            return 1000000
        end,
        players = function(): number
            return players
        end,
    }
    return {
        world = world,
        players = createStore({ services = services, storeName = "spec-players" }),
        worlds = createStore({ services = services, storeName = "spec-worlds" }),
        setPlayers = function(count: number)
            players = count
        end,
    }
end

local function load(store: KuraTypes.Store, from: number, count: number)
    for userId = from, from + count - 1 do
        assert(store.loadAsync(userId).ok, "the record did not load")
    end
end

local function capacityWarnings(world: TestingTypes.MemoryWorld): number
    local count = 0
    for _, message in world.warnings do
        if string.find(message, "records with", 1, true) ~= nil then
            count += 1
        end
    end
    return count
end

return function(spec: SpecTypes.Spec)
    spec.test("a server past (60 + 40 x players) / 6 records warns once, both instances counted", function(expect)
        local made = stage()
        load(made.players, 1000000001, 6)
        load(made.worlds, 1000000101, 4)
        expect.equal(capacityWarnings(made.world), 0, "10 records with no player is the limit")
        load(made.worlds, 1000000105, 1)
        expect.equal(capacityWarnings(made.world), 1, "the 11th record of the server warns")
        expect.equal(made.world.counts["records.overCapacity"], 1)
        load(made.players, 1000000007, 3)
        expect.equal(capacityWarnings(made.world), 1, "once per server")
    end)

    spec.test("each player raises the limit by about seven records", function(expect)
        local made = stage()
        made.setPlayers(1)
        load(made.worlds, 1000000101, 16)
        expect.equal(capacityWarnings(made.world), 0, "16 records with one player")
        load(made.worlds, 1000000117, 1)
        expect.equal(capacityWarnings(made.world), 1)
    end)

    spec.test("a released record leaves the count", function(expect)
        local made = stage()
        load(made.worlds, 1000000101, 9)
        local loaded = made.worlds.loadAsync(1000000110)
        assert(loaded.ok, "the record did not load")
        made.worlds.releaseAsync(loaded.value)
        load(made.worlds, 1000000111, 1)
        expect.equal(capacityWarnings(made.world), 0)
    end)
end
