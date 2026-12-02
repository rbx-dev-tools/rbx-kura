-- The two entry points of a purchase (requirement T5): `processAsync` for ProcessReceipt and
-- `processBoundAsync` for a handler bound with BindReceiptHandler answer from the same received ids, so
-- a purchase delivered through both is granted once. And the optional retry of a failed save
-- inside the same call (`retrySaves`). On the real core, through the receipt bench.
local ReceiptBenchFormat = require("../../bench/modules/ReceiptBenchFormat")
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createReceiptBench = require("../../bench/modules/createReceiptBench")

local USER = ReceiptBenchFormat.USER

-- Starts a call that may wait, and gives what it answered once it did.
local function start<T>(call: () -> T): () -> T?
    local answer: { value: T? } = {}
    local thread = coroutine.create(function()
        answer.value = call()
    end)
    local ok, problem = coroutine.resume(thread)
    if not ok then
        error(debug.traceback(thread, tostring(problem)), 0)
    end
    return function(): T?
        return answer.value
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("one purchase through both entry points is delivered once", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        -- Granted through ProcessReceipt, its save failed: the platform asks again, this time
        -- through the bound handler.
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")
        expect.equal(a.store.saveAsync(USER), "Saved")
        expect.equal(a.receipts.processBoundAsync(bench.receipt("r1")), "Processed")
        expect.equal(bench.granted("r1"), 1, "granted once")

        -- Granted through the bound handler, replayed through ProcessReceipt on another server.
        expect.equal(a.receipts.processBoundAsync(bench.receipt("r2")), "Processed")
        a.leave(USER)
        bench.world.advance(5)
        local b = bench.sellCoins("b")
        expect.truthy(b.load(USER))
        expect.equal(b.receipts.processAsync(bench.receipt("r2")), "PurchaseGranted")
        expect.equal(b.receipts.processBoundAsync(bench.receipt("r2")), "Processed")
        expect.equal(bench.granted("r2"), 1, "granted once")
        local wallet = bench.stored(USER)
        expect.equal(wallet and wallet.coins, 2 * ReceiptBenchFormat.COINS)
    end)

    spec.test("a bound handler answers NotProcessedYet where ProcessReceipt would", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        expect.equal(a.receipts.processBoundAsync(bench.receipt("r1")), "NotProcessedYet", "no session")
        a.load(USER)
        expect.equal(a.receipts.processBoundAsync(bench.receipt("r1", 999)), "NotProcessedYet", "no handler")
        expect.equal(a.receipts.products(), { ReceiptBenchFormat.PRODUCT }, "the filter of the handler")
    end)

    spec.test("with retrySaves, a failed save is tried again inside the same call", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a", { retrySaves = 2 })
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        local answer = start(function(): ReceiptTypes.Answer
            return a.receipts.processAsync(bench.receipt("r1"))
        end)
        expect.equal(answer(), nil, "the call waits before its next try")
        expect.equal(bench.granted("r1"), 0)
        bench.world.advance(ReceiptFormat.RETRY_SECONDS)
        expect.equal(answer(), "PurchaseGranted", "acknowledged by the same call")
        expect.equal(bench.granted("r1"), 1)
        expect.equal(bench.world.counts[ReceiptFormat.COUNT_RETRIED], 1)
    end)

    spec.test("without retrySaves a failed save answers at once, and a refusal is never retried", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")

        local b = createReceiptBench().sellCoins("b", { retrySaves = 3 })
        b.load(USER)
        expect.equal(b.receipts.processAsync(bench.receipt("r2", 999)), "NotProcessedYet", "no grant, no wait")
    end)

    spec.test("the retries stop when the server closes", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a", { retrySaves = 5 })
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        local answer = start(function(): ReceiptTypes.Answer
            return a.receipts.processAsync(bench.receipt("r1"))
        end)
        bench.world.close("a")
        bench.world.advance(ReceiptFormat.RETRY_SECONDS)
        expect.equal(answer(), "NotProcessedYet")
        expect.equal(bench.world.counts[ReceiptFormat.COUNT_RETRIED], 1, "no try after the close")
    end)

    spec.test("retrySaves takes a whole number", function(expect)
        local bench = createReceiptBench()
        expect.fails(function()
            bench.sellCoins("a", { retrySaves = 1.5 })
        end)
    end)
end
