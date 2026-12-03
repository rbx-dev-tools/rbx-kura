-- The receipts module on the real core (requirement T5): every case runs servers of one simulated
-- experience, and reads what the key holds.
local Kura = require("./roblox_packages/Kura")
local KuraTypes = require("../../src/KuraTypes")
local ReceiptBenchFormat = require("../../bench/modules/ReceiptBenchFormat")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createReceiptBench = require("../../bench/modules/createReceiptBench")
local createReceipts = require("./createReceipts")
local createStore = require("../../src/core/store/createStore")

local USER = ReceiptBenchFormat.USER
local COINS = ReceiptBenchFormat.PRODUCT

return function(spec: SpecTypes.Spec)
    spec.test("the purchase id and the grant reach the key in the same write", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        expect.truthy(a.load(USER))
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(a.saves(), 1)
        local wallet, receipts = bench.stored(USER)
        expect.equal(wallet, { coins = 100, grants = { r1 = 1 } })
        expect.equal(receipts, { r1 = 1 })
    end)

    spec.test("a record that never saw a purchase has no receipts zone", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        expect.equal(a.store.saveAsync(USER), "Saved")
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, nil)
    end)

    spec.test("a replayed receipt never grants twice, on this server or another", function(expect)
        local bench = createReceiptBench()
        local a, b = bench.sellCoins("a"), bench.sellCoins("b")
        a.load(USER)
        a.receipts.processAsync(bench.receipt("r1"))
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted", "replay on a")
        expect.equal(a.saves(), 1, "answered from what the key holds")
        a.leave(USER)
        expect.truthy(b.load(USER))
        local before = b.saves()
        expect.equal(b.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted", "replay on b")
        expect.equal(b.saves(), before, "answered from what the load saw")
        b.store.saveAsync(USER)
        expect.equal(bench.granted("r1"), 1)
        expect.equal((bench.stored(USER)), { coins = 100, grants = { r1 = 1 } })
    end)

    spec.test("a save that landed but raised is answered NotProcessedYet, then recognised", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "after")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")
        expect.equal(bench.granted("r1"), 1, "the write landed")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet", "value cannot move")
        expect.equal(a.store.saveAsync(USER), "Saved")
        local saves = a.saves()
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(a.saves(), saves, "the save saw the receipt in the key: no other save is needed")
        expect.equal(bench.granted("r1"), 1)
    end)

    spec.test("a landed purchase is answered from the key by the next server", function(expect)
        local bench = createReceiptBench()
        local a, b = bench.sellCoins("a"), bench.sellCoins("b")
        a.load(USER)
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "after")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")
        bench.world.stop("a")
        expect.truthy(b.load(USER), "b takes the record of the dead server")
        expect.equal(b.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        b.store.saveAsync(USER)
        expect.equal(bench.granted("r1"), 1)
    end)

    spec.test("a grant that cannot land is never acknowledged, and goes with the session", function(expect)
        local bench = createReceiptBench()
        local a, b = bench.sellCoins("a"), bench.sellCoins("b")
        a.load(USER)
        for _ = 1, 3 do
            bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
            expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")
        end
        expect.equal(bench.granted("r1"), 0)
        local held = a.wallet(USER)
        expect.equal(held and held.grants, { r1 = 1 }, "granted once in memory, whatever the replays")
        bench.world.stop("a")
        expect.truthy(b.load(USER))
        expect.equal(b.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted", "the next server grants")
        expect.equal((bench.stored(USER)), { coins = 100, grants = { r1 = 1 } })
    end)

    spec.test("a session that lost its record to another server acknowledges nothing", function(expect)
        local bench = createReceiptBench()
        local a, b = bench.sellCoins("a"), bench.sellCoins("b")
        a.load(USER)
        bench.world.freeze("a")
        expect.truthy(b.load(USER), "b takes over the server that stays still")
        bench.world.thaw("a")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")
        expect.equal(bench.granted("r1"), 0)
        expect.equal(b.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(bench.granted("r1"), 1)
    end)

    spec.test("a replay that arrives while the save is in flight does not grant again", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        a.hold(true)
        local answers: { ReceiptTypes.Answer } = {}
        for _ = 1, 2 do
            coroutine.wrap(function()
                table.insert(answers, a.receipts.processAsync(bench.receipt("r1")))
            end)()
        end
        local wallet = a.wallet(USER)
        expect.equal(wallet and wallet.grants, { r1 = 1 })
        a.resume()
        a.resume()
        expect.equal(answers, { "PurchaseGranted", "PurchaseGranted" })
        expect.equal(bench.granted("r1"), 1)
    end)

    spec.test("a save carries the receipts of the instant it left", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        a.hold(true)
        coroutine.wrap(a.receipts.processAsync)(bench.receipt("r1"))
        coroutine.wrap(a.receipts.processAsync)(bench.receipt("r2"))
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
        local a = bench.sellCoins("a")
        a.load(USER)
        local old = Kura.internal.hostOf(a.store).sessionOf(Kura.internal.hostOf(a.store).recordOf(USER))
        a.leave(USER)
        a.load(USER)
        local afterSave = a.plugin.afterSave
        if old == nil or afterSave == nil then
            error("no session or no plug-in")
        end
        local save: KuraTypes.SaveContext =
            { session = old, revision = 9, releases = false, memory = { receipts = { r1 = 1 } }, written = true }
        afterSave(old, "Saved", { receipts = { r1 = 1 } }, save)
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(bench.granted("r1"), 1, "r1 was not taken as saved: it was granted and saved")
    end)

    spec.test("a shutdown during a purchase: the save in flight decides, nothing new starts", function(expect)
        local bench = createReceiptBench()
        local a, b = bench.sellCoins("a"), bench.sellCoins("b")
        a.load(USER)
        a.hold(true)
        local answers: { ReceiptTypes.Answer } = {}
        coroutine.wrap(function()
            table.insert(answers, a.receipts.processAsync(bench.receipt("r1")))
        end)()
        bench.world.close("a")
        a.hold(false)
        expect.equal(a.receipts.processAsync(bench.receipt("r2")), "NotProcessedYet", "closing")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet", "closing, even in memory")
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "after")
        a.resume()
        expect.equal(answers, { "NotProcessedYet" })
        bench.world.advance(5)
        expect.truthy(b.load(USER))
        expect.equal(b.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(b.receipts.processAsync(bench.receipt("r2")), "PurchaseGranted")
        expect.equal(bench.granted("r1"), 1)
        expect.equal(bench.granted("r2"), 1)
    end)

    spec.test("the module is created before any record is loaded", function(expect)
        local store = createStore({
            services = createMemoryWorld().server("a"),
            storeName = "spec",
        })
        expect.truthy(store.loadAsync(USER).ok)
        expect.fails(function()
            createReceipts(store)
        end)
    end)

    spec.test("a second handler replaces the first with a warning, and a cleanup removes only its own", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted", "the first handler")
        local warnings = #bench.world.warnings
        local calls = 0
        local removeSecond = a.receipts.handleWith(COINS, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            calls += 1
            return a.store.apply(receipt.PlayerId, a.grantCoins, { purchaseId = receipt.PurchaseId, coins = 1 }).ok
        end)
        expect.equal(#bench.world.warnings, warnings + 1, "replacing warns")
        expect.equal(a.receipts.products(), { COINS }, "one handler for the product")
        expect.equal(a.receipts.processAsync(bench.receipt("r2")), "PurchaseGranted")
        expect.equal(calls, 1, "the second handler granted it")
        local removeThird = a.receipts.handleWith(COINS, function(_: ReceiptTypes.ReceiptInfo): boolean
            calls += 1
            return false
        end)
        removeSecond()
        expect.equal(a.receipts.products(), { COINS }, "the cleanup of a replaced handler removes nothing")
        removeThird()
        expect.equal(a.receipts.products(), {}, "its own cleanup removes it")
        expect.equal(
            a.receipts.processAsync(bench.receipt("r3")),
            "NotProcessedYet",
            "an unknown product is not granted"
        )
        expect.equal(bench.granted("r3"), 0)
        expect.equal(
            a.receipts.processAsync(bench.receipt("r1")),
            "PurchaseGranted",
            "a granted purchase still answers"
        )
        expect.equal(a.receipts.processAsync(bench.receipt("r2")), "PurchaseGranted")
        expect.equal(bench.granted("r1") + bench.granted("r2"), 2, "each granted once")
        expect.equal(calls, 1)
    end)

    spec.test("a grant the game writes itself is recorded with its receipt", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        local delivered: { string } = {}
        local accept = false
        a.receipts.handleWith(502, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            if accept then
                table.insert(delivered, receipt.PurchaseId)
            end
            return accept
        end)
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("g1", 502)), "NotProcessedYet", "the grant refused")
        accept = true
        expect.equal(a.receipts.processAsync(bench.receipt("g1", 502)), "PurchaseGranted")
        expect.equal(a.receipts.processAsync(bench.receipt("g1", 502)), "PurchaseGranted")
        expect.equal(delivered, { "g1" })
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, { g1 = 1 })
    end)

    spec.test("the key keeps the most recent purchase ids, in the order they arrived", function(expect)
        local bench = createReceiptBench()
        local a, b = bench.sellCoins("a", { kept = 3 }), bench.sellCoins("b", { kept = 3 })
        a.load(USER)
        for index = 1, 4 do
            a.receipts.processAsync(bench.receipt(`r{index}`))
        end
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, { r2 = 2, r3 = 3, r4 = 4 })
        a.leave(USER)
        b.load(USER)
        b.receipts.processAsync(bench.receipt("r5"))
        local _, later = bench.stored(USER)
        expect.equal(later, { r3 = 3, r4 = 4, r5 = 5 })
    end)

    spec.test("the state of a session is dropped when it ends", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        a.receipts.processAsync(bench.receipt("r1"))
        a.leave(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet")
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(bench.granted("r1"), 1)
    end)
    spec.test("an allow hook that refuses everything never refuses a paid purchase", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        local asked = 0
        a.store.allow(function(request: KuraTypes.Request): KuraTypes.AllowReason?
            asked += if request.mandatory then 1 else 100
            return "Closed"
        end)
        expect.truthy(a.load(USER))
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        expect.equal(asked, 1, "a grant is asked about as mandatory, and its answer ignored (A14)")
        expect.equal((bench.stored(USER)), { coins = 100, grants = { r1 = 1 } })
    end)
end
