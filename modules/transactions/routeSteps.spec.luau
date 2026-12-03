-- Where the steps of a transaction go (design 36.3, 36.4): grouped by participant, participants in
-- name order, the steps of each in the order given, each on the instance that declares it.
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransactionTypes = require("./TransactionTypes")
local createItemStore = require("../../bench/transactions/createItemStore")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local hostOf = require("../../src/core/store/hostOf")
local registerTransactions = require("./registerTransactions")
local routeSteps = require("./routeSteps")

local function step(id: KuraTypes.Id, operation: string, args: unknown): KuraTypes.OperationStep
    return { kind = "operation", id = id, operation = operation, args = args }
end

return function(spec: SpecTypes.Spec)
    spec.test("steps are grouped by record, participants sorted, steps in the order given", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("job"), "Players")
        local _, state = registerTransactions(hostOf(players.store))
        local routed = routeSteps(state, {
            step(1002, "Players.take", "a"),
            step("chest", "Players.put", "a"),
            step(1001, "Players.put", "b"),
            step(1002, "Players.put", "b"),
        })
        assert(routed ~= nil, "routed")
        expect.equal(routed.participants, { "player/u1001", "player/u1002", "world/wchest" })
        local expected: { [string]: { KuraTypes.NamedStep } } = {
            ["player/u1001"] = { { operation = "Players.put", args = "b" } },
            ["player/u1002"] = { { operation = "Players.take", args = "a" }, { operation = "Players.put", args = "b" } },
            ["world/wchest"] = { { operation = "Players.put", args = "a" } },
        }
        expect.equal(routed.steps, expected)
        expect.equal(routeSteps(state, {}), { participants = {}, steps = {}, places = {} }, "no step, no participant")
    end)

    spec.test("a step of another instance is named with its store, and placed on it", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local _, state = registerTransactions(hostOf(players.store), nil, { hostOf(worlds.store) })
        local routed = routeSteps(state, { step(1001, "Players.take", "a"), step("plot", "Worlds.put", "a") })
        assert(routed ~= nil, "routed")
        expect.equal(routed.participants, { "Worlds:world/wplot", "player/u1001" })
        local place: TransactionTypes.Place = routed.places["Worlds:world/wplot"]
        expect.equal(place.record, "world/wplot")
        expect.equal(place.member, state.members[2])
        expect.equal(routed.places["player/u1001"].member, state.members[1])
    end)
end
