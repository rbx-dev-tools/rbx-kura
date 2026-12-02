local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local developerProduct = require("./developerProduct")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("ProcessReceipt grants the product once", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local shared = declareCoins(store)
        local marketplace: { ProcessReceipt: ((info: Receipts.ReceiptInfo) -> string)? } = {}
        local game = {
            GetService = function(_: unknown, _: string)
                return marketplace
            end,
        }
        -- `any`: a plain table stands for the enums, whose types only the engine can make.
        local enum: any = { ProductPurchaseDecision = { PurchaseGranted = "granted", NotProcessedYet = "not yet" } }
        developerProduct(store, shared.coins, game, enum)
        expect.truthy(store.loadAsync(USER).ok)
        local processReceipt = marketplace.ProcessReceipt
        expect.truthy(processReceipt, "ProcessReceipt is set")
        if processReceipt ~= nil then
            local info: Receipts.ReceiptInfo = { PurchaseId = "purchase-1", PlayerId = USER, ProductId = 1234567890 }
            expect.equal(processReceipt(info), "granted")
            expect.equal(processReceipt(info), "granted", "asked again")
        end
        expect.equal(store.read(USER, shared.coins), { balance = 500 })
        expect.equal(world.failures, {})
    end)
end
