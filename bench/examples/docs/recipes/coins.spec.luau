local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("coins are earned, spent, and refused when there are not enough", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.truthy(playerData.apply(USER, shared.earn, 50).ok)
        expect.equal(playerData.apply(USER, shared.spend, 80).ok, false)
        expect.truthy(playerData.apply(USER, shared.spend, 30).ok)
        expect.equal(playerData.read(USER, shared.coins), { balance = 20 })
        expect.equal(world.failures, {})
    end)
end
