local Receipts = require("../../../../modules/receipts")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local createFakeRoblox = require("../createFakeRoblox")
local receiptsTwoStores = require("./receiptsTwoStores")

local USER = 1234567890

-- The data of one slice of the user's record in a store.
local function storedSlice(world: Testing.MemoryWorld, store: string, slice: string): unknown
    local record: { [unknown]: unknown } = asTable(world.stored(store, "u1234567890")) or {}
    local data: { [unknown]: unknown } = asTable(record.data) or {}
    return data[slice]
end

return function(spec: SpecTypes.Spec)
    spec.test("one ProcessReceipt grants the products of both stores, each once", function(expect)
        local world = Testing.createMemoryWorld()
        local server = createFakeRoblox(world, "server-a")
        server.run(receiptsTwoStores)
        server.join(USER)
        local coins: Receipts.ReceiptInfo = { PurchaseId = "c1", PlayerId = USER, ProductId = 1234567890 }
        local egg: Receipts.ReceiptInfo = { PurchaseId = "e1", PlayerId = USER, ProductId = 1234567891 }
        expect.equal(server.purchase(coins), "PurchaseGranted")
        expect.equal(server.purchase(egg), "PurchaseGranted")
        expect.equal(server.purchase(egg), "PurchaseGranted", "asked again")
        expect.equal(storedSlice(world, "players", "coins"), { balance = 100 })
        expect.equal(storedSlice(world, "pets", "eggs"), { count = 1 }, "granted once")
        expect.equal(world.failures, {})
    end)
end
