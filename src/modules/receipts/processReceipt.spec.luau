-- The steps of `processReceipt` that refuse before any grant: a closed shop, value that cannot move, and a
-- product whose grant is missing, refused or broken. On the real core, through the receipt bench.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptBenchFormat = require("./ReceiptBenchFormat")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local anyHasText = require("../../../bench/libraries/anyHasText")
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

    spec.test("nothing is granted or acknowledged while value cannot move", function(expect)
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

    spec.test("a grant that yields is stopped where it stands, and records nothing", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        local threads: { thread } = {}
        local resumed = 0
        -- Waits for something before it grants, as a grant that calls a service would.
        a.receipts.handleWith(505, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            table.insert(threads, coroutine.running())
            coroutine.yield()
            resumed += 1
            return a.playerData.apply(USER, a.grantCoins, { coins = 100, purchaseId = receipt.PurchaseId }).ok
        end)
        a.load(USER)
        local warnings = #bench.world.warnings
        expect.equal(a.receipts.process(bench.receipt("r1", 505)), "NotProcessedYet")
        expect.equal(#threads, 1, "the grant ran once")
        expect.equal(coroutine.status(threads[1]), "dead", "the thread of the grant is closed")
        expect.equal(coroutine.resume(threads[1]), false, "nothing can run the rest of the grant")
        expect.equal(resumed, 0)
        expect.equal(a.saves(), 0, "no save was asked for")
        local held = a.wallet(USER)
        expect.equal(held and held.coins, 0, "nothing was granted")
        expect.truthy(#bench.world.warnings > warnings, "the yield is reported")
        local warning = bench.world.warnings[#bench.world.warnings]
        expect.truthy(string.find(warning, "yielded", 1, true), warning)
        expect.truthy(string.find(warning, "processReceipt.spec", 1, true), "the stack names the grant: " .. warning)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, nil, "no purchase id was recorded")
        -- The platform asks again: the grant yields again, and still nothing is acknowledged.
        expect.equal(a.receipts.process(bench.receipt("r1", 505)), "NotProcessedYet")
        expect.equal(#threads, 2)
        -- The grants of the game, in this thread again, are still receipts for the core.
        expect.equal(a.receipts.process(bench.receipt("r2")), "PurchaseGranted")
    end)

    spec.test("a grant that yields is stopped there, and one that changed the data keeps its receipt", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        local resumed = { before = false, after = false }
        -- Yields before it grants: nothing changed, nothing recorded, the platform asks again.
        a.receipts.handleWith(505, function(_: ReceiptTypes.ReceiptInfo): boolean
            coroutine.yield()
            resumed.before = true
            return true
        end)
        -- Grants, then yields: a save meanwhile would carry the coins without the purchase id.
        a.receipts.handleWith(506, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            a.playerData.apply(USER, a.grantCoins, { purchaseId = receipt.PurchaseId, coins = 10 })
            coroutine.yield()
            resumed.after = true
            return true
        end)
        a.load(USER)
        expect.equal(a.receipts.process(bench.receipt("r1", 505)), "NotProcessedYet")
        expect.equal(a.saves(), 0, "no save for a grant that changed nothing")
        local held = a.wallet(USER)
        expect.equal(held and held.coins, 0)

        expect.equal(a.receipts.process(bench.receipt("r2", 506)), "PurchaseGranted", "kept with what it changed")
        expect.equal(a.receipts.process(bench.receipt("r2", 506)), "PurchaseGranted")
        expect.equal(bench.granted("r2"), 1, "granted once, never again on a replay")
        expect.equal(resumed, { before = false, after = false }, "the rest of a yielding grant never runs")
        expect.truthy(anyHasText(bench.world.warnings, "yielded"), "the yield is reported")
    end)
end
