local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local dailyReward = require("./dailyReward")
local declareCoins = require("./coins")

local USER = 1234567890
local DAY = 86400

return function(spec: SpecTypes.Spec)
    spec.test("the reward is claimed once a day, on the service's clock", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local shared = declareCoins(store)
        local claim = dailyReward(store, shared.earn)
        expect.equal(claim(USER).ok, false, "nothing is claimed before the load")
        expect.truthy(store.loadAsync(USER).ok)
        local first = claim(USER)
        expect.truthy(first.ok, "a first session has a stamp too")
        local values = if first.ok then first.value else {}
        expect.equal(values[1], nil, "the claim returns no value")
        expect.equal(values[2], nil, "the earn returns no value")
        local again = claim(USER)
        expect.equal(again, {
            ok = false,
            reason = "Refused",
            detail = "AlreadyClaimed",
            step = {
                index = 1,
                operation = "Daily.claim",
                slice = "daily",
                cause = { kind = "refused", result = "AlreadyClaimed" },
            },
        }, "the refusal the page shows")
        expect.equal(store.read(USER, shared.coins), { balance = 100 })
        expect.equal(world.failures, {})
    end)

    spec.test("a session that crosses midnight claims again once the record is saved", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local shared = declareCoins(store)
        local claim = dailyReward(store, shared.earn)
        expect.truthy(store.loadAsync(USER).ok)
        expect.truthy(claim(USER).ok)
        world.advance(DAY)
        expect.truthy(claim(USER).ok)
        expect.equal(world.failures, {})
    end)

    spec.test("a later session on another day claims again", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local store = Kura.createStore({ services = world.server(job), storeName = "docs" })
            local shared = declareCoins(store)
            return store, shared, dailyReward(store, shared.earn)
        end
        local a, _, claimA = start("a")
        local first = a.loadAsync(USER)
        expect.truthy(claimA(USER).ok)
        if first.ok then
            expect.equal(a.releaseAsync(first.value), "Saved")
        end
        world.advance(DAY * 2)
        local b, sharedB, claimB = start("b")
        expect.truthy(b.loadAsync(USER).ok)
        expect.truthy(claimB(USER).ok)
        expect.equal(b.read(USER, sharedB.coins), { balance = 200 })
        expect.equal(world.failures, {})
    end)
end
