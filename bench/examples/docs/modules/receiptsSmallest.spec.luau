local Receipts = require("../../../../modules/receipts")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local createFakeRoblox = require("../createFakeRoblox")
local receiptsSmallest = require("./receiptsSmallest")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("one purchase gives 100 coins once and keeps its id in meta.receipts", function(expect)
        local world = Testing.createMemoryWorld()
        local server = createFakeRoblox(world, "server-a")
        server.run(receiptsSmallest)
        server.join(USER)
        local receipt: Receipts.ReceiptInfo = { PurchaseId = "a1b2c3", PlayerId = USER, ProductId = 1234567890 }
        expect.equal(server.purchase(receipt), "PurchaseGranted")
        expect.equal(server.purchase(receipt), "PurchaseGranted", "asked again")
        local record: { [unknown]: unknown } = asTable(world.stored("mygame", "u1234567890")) or {}
        local data: { [unknown]: unknown } = asTable(record.data) or {}
        local meta: { [unknown]: unknown } = asTable(record.meta) or {}
        expect.equal(data.coins, { balance = 100 }, "granted once")
        expect.equal(meta.receipts, { a1b2c3 = 1 }, "the page's stored excerpt")
        expect.equal(world.failures, {})
    end)
end
