local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("coins are earned, spent, and refused when there are not enough", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(store)
        expect.truthy(store.loadAsync(USER).ok)
        expect.truthy(store.apply(USER, shared.earn, 50).ok)
        expect.equal(store.apply(USER, shared.spend, 80).ok, false)
        expect.truthy(store.apply(USER, shared.spend, 30).ok)
        expect.equal(store.read(USER, shared.coins), { balance = 20 })
        expect.equal(world.failures, {})
    end)
end
