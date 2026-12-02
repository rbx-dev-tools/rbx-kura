local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local dailyReward = require("./dailyReward")
local declareCoins = require("./coins")

local USER = 1234567890
local DAY = 86400

return function(spec: SpecTypes.Spec)
    spec.test("the reward is claimed once a day", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local claim = dailyReward(playerData, shared.earn)
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.truthy(claim(USER, 100 * DAY).ok)
        local again = claim(USER, 100 * DAY + 60)
        expect.equal(if again.ok then nil else again.reason, "Refused")
        expect.equal(playerData.read(USER, shared.coins), { balance = 100 })
        expect.truthy(claim(USER, 101 * DAY).ok)
        expect.equal(playerData.read(USER, shared.coins), { balance = 200 })
        expect.equal(world.failures, {})
    end)
end
