local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local robux = require("./robux")

local ALICE, BOB = 1234567890, 1234567891
local COINS_PRODUCT = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a purchase gives 500 coins once, even when Roblox asks again", function(expect)
        local world = Testing.createMemoryWorld()
        local server = createFakeRoblox(world, "server-a")
        server.run(robux)
        server.join(ALICE)
        local receipt: PlayerData.ReceiptInfo =
            { PurchaseId = "purchase-1", PlayerId = ALICE, ProductId = COINS_PRODUCT }
        expect.equal(server.purchase(receipt), "PurchaseGranted")
        expect.equal(server.stat(ALICE, "Coins"), 500)
        expect.equal(server.purchase(receipt), "PurchaseGranted", "asked again")
        expect.equal(server.stat(ALICE, "Coins"), 500, "granted once")
        local absent: PlayerData.ReceiptInfo = { PurchaseId = "purchase-2", PlayerId = BOB, ProductId = COINS_PRODUCT }
        expect.equal(server.purchase(absent), "NotProcessedYet", "the buyer is not on this server")
        expect.equal(world.failures, {})
    end)
end
