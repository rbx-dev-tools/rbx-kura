local PluginTypes = require("../PluginTypes")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createHostDouble = require("./createHostDouble")
local createReceipts = require("./createReceipts")

local USER = 1234567890
local COINS = 501

type Server = { double: createHostDouble.HostDouble, receipts: ReceiptTypes.Receipts }

local function createServer(store: createHostDouble.Store, job: string, config: ReceiptTypes.Config?): Server
    local double = createHostDouble(store, job)
    local receipts = createReceipts(double.host, config)
    receipts.handle(COINS, double.grantCoins, function(receipt: ReceiptTypes.ReceiptInfo): createHostDouble.GrantArgs
        return { purchaseId = receipt.PurchaseId, coins = 100 }
    end)
    return { double = double, receipts = receipts }
end

local function receiptOf(purchaseId: string, productId: number?): ReceiptTypes.ReceiptInfo
    return { PurchaseId = purchaseId, PlayerId = USER, ProductId = productId or COINS }
end

-- How many times the key holds the grant of a purchase.
local function granted(store: createHostDouble.Store, purchaseId: string): number
    local stored = store[USER]
    return if stored ~= nil then stored.wallet.grants[purchaseId] or 0 else 0
end

return function(spec: SpecTypes.Spec)
    spec.test("the purchase id and the grant reach the key in the same write", function(expect)
        local store: createHostDouble.Store = {}
        local server = createServer(store, "a")
        server.double.load(USER)
        expect.equal(server.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(server.double.saves(), 1)
        expect.equal(store[USER].wallet, { coins = 100, grants = { r1 = 1 } })
        expect.equal(store[USER].zones.receipts, { r1 = 1 })
    end)

    spec.test("a record that never saw a purchase has no receipts zone", function(expect)
        local store: createHostDouble.Store = {}
        local server = createServer(store, "a")
        server.double.load(USER)
        server.double.host.saveAsync(USER)
        expect.equal(store[USER].zones.receipts, nil)
    end)

    spec.test("a replayed receipt never grants twice, on this server or another", function(expect)
        local store: createHostDouble.Store = {}
        local a, b = createServer(store, "a"), createServer(store, "b")
        a.double.load(USER)
        a.receipts.process(receiptOf("r1"))
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted", "replay on a")
        expect.equal(a.double.saves(), 1, "answered from what the key holds")
        b.double.load(USER)
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted", "replay on b")
        expect.equal(b.double.saves(), 0)
        b.double.host.saveAsync(USER)
        expect.equal(granted(store, "r1"), 1)
        expect.equal(store[USER].wallet.coins, 100)
    end)

    spec.test("a save that landed but raised is answered NotProcessedYet, then recognised", function(expect)
        local store: createHostDouble.Store = {}
        local a = createServer(store, "a")
        a.double.load(USER)
        a.double.script("SavedThenRaised")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        expect.equal(granted(store, "r1"), 1, "the write landed")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet", "value is frozen")
        a.double.host.saveAsync(USER)
        expect.equal(a.double.saves(), 2)
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(a.double.saves(), 2, "the save saw the receipt in the key: no other save is needed")
        expect.equal(granted(store, "r1"), 1)
    end)

    spec.test("a landed purchase is answered from the key by the next server", function(expect)
        local store: createHostDouble.Store = {}
        local a, b = createServer(store, "a"), createServer(store, "b")
        a.double.load(USER)
        a.double.script("SavedThenRaised")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        a.double.lose(USER)
        b.double.load(USER)
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted")
        b.double.host.saveAsync(USER)
        expect.equal(granted(store, "r1"), 1)
    end)

    spec.test("a grant that cannot land is never acknowledged, and goes with the session", function(expect)
        local store: createHostDouble.Store = {}
        local a, b = createServer(store, "a"), createServer(store, "b")
        a.double.load(USER)
        a.double.script("Failed")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        for _ = 1, 3 do
            a.double.script("Unknown")
            a.double.host.saveAsync(USER)
            expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        end
        expect.equal(granted(store, "r1"), 0)
        a.double.lose(USER)
        b.double.load(USER)
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted", "the next server grants")
        expect.equal(granted(store, "r1"), 1)
        expect.equal(store[USER].wallet.coins, 100)
    end)

    spec.test("a session that finds another owner acknowledges nothing", function(expect)
        local store: createHostDouble.Store = {}
        local a, b = createServer(store, "a"), createServer(store, "b")
        a.double.load(USER)
        b.double.load(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        expect.equal(granted(store, "r1"), 0)
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(granted(store, "r1"), 1)
    end)

    spec.test("a replay that arrives while the save is in flight does not grant again", function(expect)
        local store: createHostDouble.Store = {}
        local a = createServer(store, "a")
        a.double.load(USER)
        a.double.hold(true)
        local answers: { ReceiptTypes.Answer } = {}
        for _ = 1, 2 do
            coroutine.wrap(function()
                table.insert(answers, a.receipts.process(receiptOf("r1")))
            end)()
        end
        local wallet = a.double.wallet(USER)
        expect.equal(wallet and wallet.grants, { r1 = 1 })
        a.double.resume()
        a.double.resume()
        expect.equal(answers, { "PurchaseGranted", "PurchaseGranted" })
        expect.equal(granted(store, "r1"), 1)
    end)

    spec.test("a save carries the receipts of the instant it was asked for", function(expect)
        local store: createHostDouble.Store = {}
        local a = createServer(store, "a")
        a.double.load(USER)
        a.double.hold(true)
        coroutine.wrap(a.receipts.process)(receiptOf("r1"))
        coroutine.wrap(a.receipts.process)(receiptOf("r2"))
        a.double.resume()
        expect.equal(store[USER].zones.receipts, { r1 = 1 }, "r2 came after the snapshot")
        expect.equal(store[USER].wallet.grants, { r1 = 1 })
        a.double.resume()
        expect.equal(store[USER].zones.receipts, { r1 = 1, r2 = 2 })
    end)

    spec.test("a late call about an older session touches nothing of the new one", function(expect)
        local store: createHostDouble.Store = {}
        local double = createHostDouble(store, "a")
        local plugin: PluginTypes.Plugin? = nil
        local receipts = createReceipts({
            plug = function(plugged: PluginTypes.Plugin)
                plugin = plugged
                double.host.plug(plugged)
            end,
            apply = double.host.apply,
            exitsOpen = double.host.exitsOpen,
            saveAsync = double.host.saveAsync,
            observe = double.host.observe,
        })
        receipts.handle(
            COINS,
            double.grantCoins,
            function(receipt: ReceiptTypes.ReceiptInfo): createHostDouble.GrantArgs
                return { purchaseId = receipt.PurchaseId, coins = 100 }
            end
        )
        double.load(USER)
        double.load(USER)
        local old: PluginTypes.Session = { id = USER, sessionId = "a#1" }
        local snapshot, afterSave = plugin and plugin.snapshot, plugin and plugin.afterSave
        expect.truthy(snapshot ~= nil and afterSave ~= nil, "the plug-in")
        if snapshot ~= nil and afterSave ~= nil then
            expect.equal(snapshot(old, "receipts"), nil)
            afterSave(old, "Saved", { receipts = { r1 = 1 } })
        end
        expect.equal(receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(granted(store, "r1"), 1, "r1 was not taken as saved: it was granted and saved")
    end)

    spec.test("a shutdown during a purchase: the save in flight decides, nothing new starts", function(expect)
        local store: createHostDouble.Store = {}
        local a, b = createServer(store, "a"), createServer(store, "b")
        a.double.load(USER)
        a.double.hold(true)
        local answers: { ReceiptTypes.Answer } = {}
        coroutine.wrap(function()
            table.insert(answers, a.receipts.process(receiptOf("r1")))
        end)()
        a.double.close()
        a.double.hold(false)
        expect.equal(a.receipts.process(receiptOf("r2")), "NotProcessedYet", "closing")
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet", "closing, even in memory")
        a.double.script("SavedThenRaised")
        a.double.resume()
        expect.equal(answers, { "NotProcessedYet" })
        b.double.load(USER)
        expect.equal(b.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(b.receipts.process(receiptOf("r2")), "PurchaseGranted")
        expect.equal(granted(store, "r1"), 1)
        expect.equal(granted(store, "r2"), 1)
    end)

    spec.test("the shop switch closes the shop", function(expect)
        local store: createHostDouble.Store = {}
        local open = false
        local a = createServer(store, "a", {
            shopOpen = function(): boolean
                return open
            end,
        })
        a.double.load(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        expect.equal(a.double.saves(), 0)
        open = true
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
    end)

    spec.test("a session loaded before the module was created is answered NotProcessedYet", function(expect)
        local store: createHostDouble.Store = {}
        local double = createHostDouble(store, "a")
        double.load(USER)
        local receipts = createReceipts(double.host)
        receipts.handleWith(COINS, function(_receipt: ReceiptTypes.ReceiptInfo): boolean
            return true
        end)
        expect.equal(receipts.process(receiptOf("r1")), "NotProcessedYet")
    end)

    spec.test("a product has one handler", function(expect)
        local a = createServer({}, "a")
        expect.fails(function()
            a.receipts.handleWith(COINS, function(_receipt: ReceiptTypes.ReceiptInfo): boolean
                return true
            end)
        end)
    end)

    spec.test("a grant the game writes itself is recorded with its receipt", function(expect)
        local store: createHostDouble.Store = {}
        local a = createServer(store, "a")
        local delivered: { string } = {}
        local accept = false
        a.receipts.handleWith(502, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            if accept then
                table.insert(delivered, receipt.PurchaseId)
            end
            return accept
        end)
        a.double.load(USER)
        expect.equal(a.receipts.process(receiptOf("g1", 502)), "NotProcessedYet", "the grant refused")
        expect.equal(store[USER].zones.receipts, nil)
        accept = true
        expect.equal(a.receipts.process(receiptOf("g1", 502)), "PurchaseGranted")
        expect.equal(a.receipts.process(receiptOf("g1", 502)), "PurchaseGranted")
        expect.equal(delivered, { "g1" })
        expect.equal(store[USER].zones.receipts, { g1 = 1 })
    end)

    spec.test("the key keeps the most recent purchase ids, in the order they arrived", function(expect)
        local store: createHostDouble.Store = {}
        local a, b = createServer(store, "a", { kept = 3 }), createServer(store, "b", { kept = 3 })
        a.double.load(USER)
        for index = 1, 4 do
            a.receipts.process(receiptOf(`r{index}`))
        end
        expect.equal(store[USER].zones.receipts, { r2 = 2, r3 = 3, r4 = 4 })
        b.double.load(USER)
        b.receipts.process(receiptOf("r5"))
        expect.equal(store[USER].zones.receipts, { r3 = 3, r4 = 4, r5 = 5 })
    end)

    spec.test("the state of a session is dropped when it ends", function(expect)
        local store: createHostDouble.Store = {}
        local a = createServer(store, "a")
        a.double.load(USER)
        a.receipts.process(receiptOf("r1"))
        a.double.lose(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "NotProcessedYet")
        a.double.load(USER)
        expect.equal(a.receipts.process(receiptOf("r1")), "PurchaseGranted")
        expect.equal(granted(store, "r1"), 1)
    end)
end
