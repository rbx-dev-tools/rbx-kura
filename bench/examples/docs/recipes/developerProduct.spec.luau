local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local developerProduct = require("./developerProduct")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("ProcessReceipt grants the product once", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local marketplace: { ProcessReceipt: ((info: PlayerData.ReceiptInfo) -> string)? } = {}
        local game = {
            GetService = function(_: unknown, _: string)
                return marketplace
            end,
        }
        local enum = { ProductPurchaseDecision = { PurchaseGranted = "granted", NotProcessedYet = "not yet" } }
        developerProduct(playerData, shared.coins, game, enum)
        expect.truthy(playerData.loadAsync(USER).ok)
        local processReceipt = marketplace.ProcessReceipt
        expect.truthy(processReceipt, "ProcessReceipt is set")
        if processReceipt ~= nil then
            local info: PlayerData.ReceiptInfo = { PurchaseId = "purchase-1", PlayerId = USER, ProductId = 1234567890 }
            expect.equal(processReceipt(info), "granted")
            expect.equal(processReceipt(info), "granted", "asked again")
        end
        expect.equal(playerData.read(USER, shared.coins), { balance = 500 })
        expect.equal(world.failures, {})
    end)
end
