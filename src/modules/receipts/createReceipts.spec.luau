-- The receipts module on the real core (requirement T5): every case runs servers of one simulated
-- experience, and reads what the key holds.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../../core/store/createPlayerData")
local createReceiptBench = require("./createReceiptBench")
local createReceipts = require("./createReceipts")

local USER = 1234567890
local COINS = 501

local function createServer(
    bench: TestingTypes.ReceiptBench,
    job: string,
    config: ReceiptTypes.Config?
): TestingTypes.ReceiptBenchServer
    local server = bench.server(job, config)
    server.receipts.handle(
        COINS,
        server.grantCoins,
        function(receipt: ReceiptTypes.ReceiptInfo): TestingTypes.ReceiptGrantArgs
            return { purchaseId = receipt.PurchaseId, coins = 100 }
        end
    )
    return server
end

local function receiptOf(purchaseId: string, productId: number?): ReceiptTypes.ReceiptInfo
    return { PurchaseId = purchaseId, PlayerId = USER, ProductId = productId or COINS }
end

-- How many times the key holds the grant of a purchase.
local function granted(bench: TestingTypes.ReceiptBench, purchaseId: string): number
    local wallet = bench.stored(USER)
    return if wallet ~= nil then wallet.grants[purchaseId] or 0 else 0
end

return function(spec: SpecTypes.Spec)
    spec.test("the purchase id and the grant reach the key in the same write", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        expect.truthy(a.load(USER))
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(a.saves(), 1)
        local wallet, receipts = bench.stored(USER)
        expect.equal(wallet, { coins = 100, grants = { r1 = 1 } })
        expect.equal(receipts, { r1 = 1 })
    end)

    spec.test("a record that never saw a purchase has no receipts zone", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, nil)
    end)

    spec.test("a replayed receipt never grants twice, on this server or another", function(expect)
        local bench = createReceiptBench()
        local a, b = createServer(bench, "a"), createServer(bench, "b")
        a.load(USER)
        a.receipts.process(receiptOf("r1"))
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted", "replay on a")
        expect.equal(a.saves(), 1, "answered from what the key holds")
        a.leave(USER)
        expect.truthy(b.load(USER))
        local before = b.saves()
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted", "replay on b")
        expect.equal(b.saves(), before, "answered from what the load saw")
        b.playerData.saveAsync(USER)
        expect.equal(granted(bench, "r1"), 1)
        expect.equal((bench.stored(USER)), { coins = 100, grants = { r1 = 1 } })
    end)

    spec.test("a save that landed but raised is answered NotProcessedYet, then recognised", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "after")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        expect.equal(granted(bench, "r1"), 1, "the write landed")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet", "value is frozen")
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local saves = a.saves()
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(a.saves(), saves, "the save saw the receipt in the key: no other save is needed")
        expect.equal(granted(bench, "r1"), 1)
    end)

    spec.test("a landed purchase is answered from the key by the next server", function(expect)
        local bench = createReceiptBench()
        local a, b = createServer(bench, "a"), createServer(bench, "b")
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "after")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        bench.world.stop("a")
        expect.truthy(b.load(USER), "b takes the record of the dead server")
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted")
        b.playerData.saveAsync(USER)
        expect.equal(granted(bench, "r1"), 1)
    end)

    spec.test("a grant that cannot land is never acknowledged, and goes with the session", function(expect)
        local bench = createReceiptBench()
        local a, b = createServer(bench, "a"), createServer(bench, "b")
        a.load(USER)
        for _ = 1, 3 do
            bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
            expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        end
        expect.equal(granted(bench, "r1"), 0)
        local held = a.wallet(USER)
        expect.equal(held and held.grants, { r1 = 1 }, "granted once in memory, whatever the replays")
        bench.world.stop("a")
        expect.truthy(b.load(USER))
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted", "the next server grants")
        expect.equal((bench.stored(USER)), { coins = 100, grants = { r1 = 1 } })
    end)

    spec.test("a session that lost its record to another server acknowledges nothing", function(expect)
        local bench = createReceiptBench()
        local a, b = createServer(bench, "a"), createServer(bench, "b")
        a.load(USER)
        bench.world.freeze("a")
        expect.truthy(b.load(USER), "b takes over the server that stays still")
        bench.world.thaw("a")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        expect.equal(granted(bench, "r1"), 0)
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(granted(bench, "r1"), 1)
    end)

    spec.test("a replay that arrives while the save is in flight does not grant again", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        a.hold(true)
        local answers: { ReceiptTypes.Answer } = {}
        for _ = 1, 2 do
            coroutine.wrap(function()
                table.insert(answers, a.receipts.process(receiptOf("r1")))
            end)()
        end
        local wallet = a.wallet(USER)
        expect.equal(wallet and wallet.grants, { r1 = 1 })
        a.resume()
        a.resume()
        expect.equal(answers, { "PurchaseGranted", "PurchaseGranted" })
        expect.equal(granted(bench, "r1"), 1)
    end)

    spec.test("a save carries the receipts of the instant it left", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        a.hold(true)
        coroutine.wrap(a.receipts.process)(receiptOf("r1"))
        coroutine.wrap(a.receipts.process)(receiptOf("r2"))
        a.resume()
        local wallet, receipts = bench.stored(USER)
        expect.equal(receipts, { r1 = 1 }, "r2 came after the snapshot")
        expect.equal(wallet and wallet.grants, { r1 = 1 })
        a.resume()
        local _, later = bench.stored(USER)
        expect.equal(later, { r1 = 1, r2 = 2 })
    end)

    spec.test("a late call about an older session touches nothing of the new one", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        local old = a.playerData.host.sessionOf(a.playerData.host.recordOf(USER))
        a.leave(USER)
        a.load(USER)
        local afterSave = a.plugin.afterSave
        if old == nil or afterSave == nil then
            error("no session or no plug-in")
        end
        local save: PlayerDataTypes.SaveContext =
            { session = old, revision = 9, releases = false, memory = { receipts = { r1 = 1 } } }
        afterSave(old, "Saved", { receipts = { r1 = 1 } }, save)
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(granted(bench, "r1"), 1, "r1 was not taken as saved: it was granted and saved")
    end)

    spec.test("a shutdown during a purchase: the save in flight decides, nothing new starts", function(expect)
        local bench = createReceiptBench()
        local a, b = createServer(bench, "a"), createServer(bench, "b")
        a.load(USER)
        a.hold(true)
        local answers: { ReceiptTypes.Answer } = {}
        coroutine.wrap(function()
            table.insert(answers, a.receipts.process(receiptOf("r1")))
        end)()
        bench.world.close("a")
        a.hold(false)
        expect.equal(a.receipts.process(receiptOf("r2")), "NotProcessedYet", "closing")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet", "closing, even in memory")
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "after")
        a.resume()
        expect.equal(answers, { "NotProcessedYet" })
        bench.world.advance(5)
        expect.truthy(b.load(USER))
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(b.receipts.process(receiptOf("r2")), "PurchaseGranted")
        expect.equal(granted(bench, "r1"), 1)
        expect.equal(granted(bench, "r2"), 1)
    end)

    spec.test("the channel `shop` closes the shop", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        local open = false
        a.playerData.host.register({
            name = "spec-switches",
            zones = {},
            allow = function(_: PlayerDataTypes.Session, channel: string): string?
                return if channel == "shop" and not open then "Closed" else nil
            end,
        })
        a.load(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        expect.equal(a.saves(), 0)
        local held = a.wallet(USER)
        expect.equal(held and held.coins, 0, "nothing was granted")
        open = true
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
    end)

    spec.test("nothing is granted or acknowledged while value is frozen", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        expect.equal(a.playerData.saveAsync(USER), "Unknown")
        expect.equal(a.receipts.process(receiptOf("r2")), "NotProcessedYet")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet", "a saved purchase either")
        local held = a.wallet(USER)
        expect.equal(held and held.grants, { r1 = 1 })
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
    end)

    spec.test("the module is created before any record is loaded", function(expect)
        local playerData = createPlayerData(createMemoryWorld().server("a"), {
            game = "spec",
            dataVersion = 1,
            environment = "test",
        })
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.fails(function()
            createReceipts(playerData)
        end)
    end)

    spec.test("a product has one handler", function(expect)
        local a = createServer(createReceiptBench(), "a")
        expect.fails(function()
            a.receipts.handleWith(COINS, function(_: ReceiptTypes.ReceiptInfo): boolean
                return true
            end)
        end)
    end)

    spec.test("a product with no handler, a refused grant and a grant that raises record nothing", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.receipts.handleWith(502, function(_: ReceiptTypes.ReceiptInfo): boolean
            return false
        end)
        a.receipts.handleWith(503, function(_: ReceiptTypes.ReceiptInfo): boolean
            error("the grant is broken")
        end)
        a.load(USER)
        for _, product in { 502, 503, 504 } do
            expect.equal(a.receipts.process(receiptOf("r1", product)), "NotProcessedYet")
        end
        expect.equal(a.saves(), 0)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, nil)
    end)

    spec.test("a grant the game writes itself is recorded with its receipt", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        local delivered: { string } = {}
        local accept = false
        a.receipts.handleWith(502, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            if accept then
                table.insert(delivered, receipt.PurchaseId)
            end
            return accept
        end)
        a.load(USER)
        expect.equal(a.receipts.process(receiptOf("g1", 502)), "NotProcessedYet", "the grant refused")
        accept = true
        expect.equal(a.receipts.process(receiptOf("g1", 502)), "PurchaseGranted")
        expect.equal(a.receipts.process(receiptOf("g1", 502)), "PurchaseGranted")
        expect.equal(delivered, { "g1" })
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, { g1 = 1 })
    end)

    spec.test("the key keeps the most recent purchase ids, in the order they arrived", function(expect)
        local bench = createReceiptBench()
        local a, b = createServer(bench, "a", { kept = 3 }), createServer(bench, "b", { kept = 3 })
        a.load(USER)
        for index = 1, 4 do
            a.receipts.process(receiptOf(`r{index}`))
        end
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, { r2 = 2, r3 = 3, r4 = 4 })
        a.leave(USER)
        b.load(USER)
        b.receipts.process(receiptOf("r5"))
        local _, later = bench.stored(USER)
        expect.equal(later, { r3 = 3, r4 = 4, r5 = 5 })
    end)

    spec.test("the state of a session is dropped when it ends", function(expect)
        local bench = createReceiptBench()
        local a = createServer(bench, "a")
        a.load(USER)
        a.receipts.process(receiptOf("r1"))
        a.leave(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        a.load(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(granted(bench, "r1"), 1)
    end)
end
