local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareShop = require("./receipts")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("each product is granted once, and the starter pack twice if bought twice", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shop = declareShop(playerData)
        expect.truthy(playerData.loadAsync(USER).ok)
        local function buy(purchaseId: string, productId: number): string
            return shop.receipts.process({ PurchaseId = purchaseId, PlayerId = USER, ProductId = productId })
        end
        expect.equal(buy("p1", 1234567890), "PurchaseGranted")
        expect.equal(buy("p1", 1234567890), "PurchaseGranted")
        expect.equal(buy("p2", 1234567891), "PurchaseGranted")
        expect.equal(buy("p3", 1234567892), "PurchaseGranted")
        expect.equal(buy("p4", 1234567892), "PurchaseGranted")
        expect.equal(playerData.read(USER, shop.gems), { amount = 1050 })
        expect.equal(playerData.read(USER, shop.perks), { starter = true })
        expect.equal(buy("p5", 999), "NotProcessedYet", "a product with no handler")
        expect.equal(world.failures, {})
    end)
end
