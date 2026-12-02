local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local shopPurchase = require("./shopPurchase")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the coins go and the item comes, or neither", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local buy = shopPurchase(playerData, shared.spend)
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.equal(buy(USER, "item-1", "sword"), "You cannot buy this.")
        playerData.apply(USER, shared.earn, 200)
        expect.equal(buy(USER, "item-1", "sword"), "Bought.")
        expect.equal(buy(USER, "item-1", "sword"), "You cannot buy this.", "the item is owned")
        expect.equal(playerData.read(USER, shared.coins), { balance = 100 })
        expect.equal(buy(USER, "item-2", "crown"), "No such item.")
        expect.equal(world.failures, {})
    end)
end
