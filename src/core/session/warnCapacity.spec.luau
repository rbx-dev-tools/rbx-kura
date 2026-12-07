-- The warning of a server that holds more records than its write budget can renew and release
-- (requirement E4, design 7.7): counted across the instances that share the server's budget, at
-- the renewal period of each, given once, and checked again when a periodic save is deferred.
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
    setAvailable: (left: number) -> (),
}

-- Two instances over one server (one for players, one for worlds), whose budgets never run low
-- until `setAvailable` says so. `renewWorlds` is the renewal period of the store of worlds.
local function stage(renewWorlds: number?): Stage
    local world = createMemoryWorld()
    local services = world.server("job-a")
    local players, available = 0, 1000000
    services.budget = {
        available = function(_: ServiceTypes.RequestType): number
            return available
        end,
        players = function(): number
            return players
        end,
    }
    return {
        world = world,
        players = createStore({ services = services, storeName = "spec-players" }),
        worlds = createStore({ services = services, storeName = "spec-worlds", renewSeconds = renewWorlds }),
        setPlayers = function(count: number)
            players = count
        end,
        setAvailable = function(left: number)
            available = left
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
        expect.equal(made.world.counts["records.overCapacity"], 1)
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

    spec.test("a renewal period of 60 s raises the limit to 60 records with no player", function(expect)
        local made = stage(60)
        load(made.worlds, 1000000101, 60)
        expect.equal(capacityWarnings(made.world), 0, "60 records renewed every 60 s are 60 writes a minute")
        load(made.worlds, 1000000161, 1)
        expect.equal(capacityWarnings(made.world), 1, "the 61st")
    end)

    spec.test("a record is counted at the period of its own instance", function(expect)
        local made = stage(60)
        -- 6 records at 10 s are 36 writes a minute, 24 at 60 s are 24 more: the whole rate of 60.
        load(made.players, 1000000001, 6)
        load(made.worlds, 1000000101, 24)
        expect.equal(capacityWarnings(made.world), 0)
        load(made.worlds, 1000000125, 1)
        expect.equal(capacityWarnings(made.world), 1)
    end)

    spec.test("players who leave put the server past the rule at the next deferred save", function(expect)
        local made = stage()
        made.setPlayers(10)
        load(made.worlds, 1000000101, 40)
        expect.equal(capacityWarnings(made.world), 0, "40 records are under the 76 of ten players")
        made.setPlayers(0)
        made.world.advance(15)
        expect.equal(capacityWarnings(made.world), 0, "no load and no deferral: nothing looked again")
        made.setAvailable(0)
        made.world.advance(15)
        expect.truthy((made.world.counts["budget.deferred"] or 0) > 0, "the renewals waited for the budget")
        expect.equal(capacityWarnings(made.world), 1, "the deferral looked again, against 10 records")
        expect.equal(made.world.counts["records.overCapacity"], 1)
        made.world.advance(60)
        expect.equal(capacityWarnings(made.world), 1, "once per server")
    end)
end
