local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local giftProducts = require("./giftProducts")

local GIVER, FRIEND = 1234567890, 1234567891
local GEMS_GIFT = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the receiver is saved before the prompt and gets the gems once", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local receipts = PlayerData.createReceipts(playerData)
        local prompted: { number } = {}
        local shop = giftProducts(playerData, receipts, function(_, productId: number)
            table.insert(prompted, productId)
        end)
        local refused = shop.promptGift(GIVER, FRIEND)
        expect.equal(if refused.ok then nil else refused.reason, "NotLoaded")
        expect.equal(prompted, {}, "no prompt without a saved receiver")
        expect.truthy(playerData.loadAsync(GIVER).ok)
        expect.truthy(shop.promptGift(GIVER, FRIEND).ok)
        expect.equal(prompted, { GEMS_GIFT })
        local receipt: PlayerData.ReceiptInfo = { PurchaseId = "p1", PlayerId = GIVER, ProductId = GEMS_GIFT }
        expect.equal(receipts.process(receipt), "PurchaseGranted")
        expect.equal(receipts.process(receipt), "PurchaseGranted")
        world.advance(60)
        expect.truthy(playerData.loadAsync(FRIEND).ok)
        expect.equal(playerData.read(FRIEND, shop.gems), { count = 100 })
        expect.equal(world.failures, {})
    end)
end
