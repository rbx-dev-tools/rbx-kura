-- The steps of `processReceipt` that refuse before any grant: a closed shop, frozen value, and a
-- product whose grant is missing, refused or broken. On the real core, through the receipt bench.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptBenchFormat = require("./ReceiptBenchFormat")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createReceiptBench = require("./createReceiptBench")

local USER = ReceiptBenchFormat.USER

return function(spec: SpecTypes.Spec)
    spec.test("the channel `shop` closes the shop", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        local open = false
        a.playerData.host.register({
            name = "spec-switches",
            zones = {},
            allow = function(_: PlayerDataTypes.Session, channel: string): PlayerDataTypes.Reason?
                return if channel == "shop" and not open then "Closed" else nil
            end,
        })
        a.load(USER)
        expect.equal(a.receipts.process(bench.receipt("r1")), "NotProcessedYet")
        expect.equal(a.saves(), 0)
        local held = a.wallet(USER)
        expect.equal(held and held.coins, 0, "nothing was granted")
        open = true
        expect.equal(a.receipts.process(bench.receipt("r1")), "PurchaseGranted")
    end)

    spec.test("nothing is granted or acknowledged while value is frozen", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        expect.equal(a.receipts.process(bench.receipt("r1")), "PurchaseGranted")
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        expect.equal(a.playerData.saveAsync(USER), "Unknown")
        expect.equal(a.receipts.process(bench.receipt("r2")), "NotProcessedYet")
        expect.equal(a.receipts.process(bench.receipt("r1")), "NotProcessedYet", "a saved purchase either")
        local held = a.wallet(USER)
        expect.equal(held and held.grants, { r1 = 1 })
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        expect.equal(a.receipts.process(bench.receipt("r1")), "PurchaseGranted")
    end)

    spec.test("a product with no handler, a refused grant and a grant that raises record nothing", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.receipts.handleWith(502, function(_: ReceiptTypes.ReceiptInfo): boolean
            return false
        end)
        a.receipts.handleWith(503, function(_: ReceiptTypes.ReceiptInfo): boolean
            error("the grant is broken")
        end)
        a.load(USER)
        for _, product in { 502, 503, 504 } do
            expect.equal(a.receipts.process(bench.receipt("r1", product)), "NotProcessedYet")
        end
        expect.equal(a.saves(), 0)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, nil)
    end)
end
