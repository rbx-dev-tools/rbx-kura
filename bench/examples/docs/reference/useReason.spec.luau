local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("../recipes/coins")
local useReason = require("./useReason")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a refusal is shown to the player, a missing session is tried again", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(store)
        local shown: { string } = {}
        local buy = useReason(store, shared.spend, function(_: number, message: string)
            table.insert(shown, message)
        end)
        buy(USER, 10)
        expect.truthy(store.loadAsync(USER).ok)
        buy(USER, 10)
        store.apply(USER, shared.earn, 30)
        buy(USER, 10)
        expect.equal(shown, { "Try again in a moment.", "You cannot buy this right now.", "20 coins left" })
        expect.equal(world.failures, {})
    end)
end
