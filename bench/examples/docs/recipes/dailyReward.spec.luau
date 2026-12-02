local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local dailyReward = require("./dailyReward")
local declareCoins = require("./coins")

local USER = 1234567890
local DAY = 86400

return function(spec: SpecTypes.Spec)
    spec.test("the reward is claimed once a day, on the service's clock", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local claim = dailyReward(playerData, shared.earn)
        expect.equal(claim(USER).ok, false, "nothing is claimed before the load")
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.truthy(claim(USER).ok, "a first session has a stamp too")
        local again = claim(USER)
        expect.equal(if again.ok then nil else again.reason, "Refused")
        expect.equal(playerData.read(USER, shared.coins), { balance = 100 })
        expect.equal(world.failures, {})
    end)

    spec.test("a later session on another day claims again", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local playerData =
                PlayerData.createPlayerData({ services = world.server(job), game = "docs", dataVersion = 1 })
            local shared = declareCoins(playerData)
            return playerData, shared, dailyReward(playerData, shared.earn)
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
