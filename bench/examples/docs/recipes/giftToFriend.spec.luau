local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local giftToFriend = require("./giftToFriend")

local ALICE, BOB = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("a gift reaches an offline friend, and a refused one says so", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local give = giftToFriend(playerData, shared.coins)
        expect.truthy(playerData.loadAsync(ALICE).ok)
        playerData.apply(ALICE, shared.earn, 80)
        local told: { string } = {}
        local function tell(message: string)
            table.insert(told, message)
        end
        give(ALICE, BOB, 500, tell)
        expect.equal(told, { "Not sent." })
        give(ALICE, BOB, 50, tell)
        world.advance(60)
        expect.equal(told, { "Not sent.", "Delivered." })
        expect.equal(playerData.read(ALICE, shared.coins), { balance = 30 })
        expect.truthy(playerData.loadAsync(BOB).ok)
        expect.equal(playerData.read(BOB, shared.coins), { balance = 50 })
        expect.equal(world.failures, {})
    end)

    spec.test("a sender who leaves before the delivery is told the gift is on its way", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local give = giftToFriend(playerData, shared.coins)
        local loaded = playerData.loadAsync(ALICE)
        playerData.apply(ALICE, shared.earn, 80)
        local bobKey = playerData.nameOf(BOB).key
        for _ = 1, 20 do
            world.failNext("UpdateAsync", bobKey, "before")
        end
        local told: { string } = {}
        give(ALICE, BOB, 50, function(message: string)
            table.insert(told, message)
        end)
        if loaded.ok then
            playerData.releaseAsync(loaded.value)
        end
        expect.equal(told, { "On its way." })
    end)
end
