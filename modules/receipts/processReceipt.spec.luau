-- The steps of `processReceipt` that refuse before any grant: a closed shop, value that cannot move, and a
-- product whose grant is missing, refused or broken; then the grants whose only change is a gift. On the
-- real core, through the receipt bench.
local Kura = require("./roblox_packages/Kura")
local KuraTypes = require("../../src/KuraTypes")
local ModuleBenchTypes = require("../../bench/modules/ModuleBenchTypes")
local ReceiptBenchFormat = require("../../bench/modules/ReceiptBenchFormat")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local anyHasText = require("../../bench/libraries/anyHasText")
local asTable = require("../../src/libraries/asTable")
local createInbox = require("../inbox/createInbox")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createReceiptBench = require("../../bench/modules/createReceiptBench")
local createReceipts = require("./createReceipts")
local createStore = require("../../src/core/store/createStore")
local readNumbers = require("../../src/libraries/readNumbers")
local readRecord = require("../../src/core/record/readRecord")

local USER = ReceiptBenchFormat.USER
-- The friend a gift is bought for, and the product of the gift.
local FRIEND = 1234567891
local GIFT = 601
-- A world of a store of its own, as a game keeps its places beside its players.
local WORLD = "w-1234"

return function(spec: SpecTypes.Spec)
    spec.test("an allow hook never refuses the grant of a purchase", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.store.allow(function(_: KuraTypes.Request): KuraTypes.AllowReason?
            return "Closed"
        end)
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
    end)

    spec.test("nothing is granted or acknowledged while value cannot move", function(expect)
        local bench = createReceiptBench()
        local a = bench.sellCoins("a")
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
        bench.world.failNext("UpdateAsync", bench.keyOf(USER), "before")
        expect.equal(a.store.saveAsync(USER), "Unknown")
        expect.equal(a.receipts.processAsync(bench.receipt("r2")), "NotProcessedYet")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "NotProcessedYet", "a saved purchase either")
        local held = a.wallet(USER)
        expect.equal(held and held.grants, { r1 = 1 })
        expect.equal(a.store.saveAsync(USER), "Saved")
        expect.equal(a.receipts.processAsync(bench.receipt("r1")), "PurchaseGranted")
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
            expect.equal(a.receipts.processAsync(bench.receipt("r1", product)), "NotProcessedYet")
        end
        expect.equal(a.saves(), 0)
        expect.equal(a.store.saveAsync(USER), "Saved")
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
            return a.store.apply(USER, a.grantCoins, { coins = 100, purchaseId = receipt.PurchaseId }).ok
        end)
        a.load(USER)
        local warnings = #bench.world.warnings
        expect.equal(a.receipts.processAsync(bench.receipt("r1", 505)), "NotProcessedYet")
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
        expect.equal(a.store.saveAsync(USER), "Saved")
        local _, receipts = bench.stored(USER)
        expect.equal(receipts, nil, "no purchase id was recorded")
        -- The platform asks again: the grant yields again, and still nothing is acknowledged.
        expect.equal(a.receipts.processAsync(bench.receipt("r1", 505)), "NotProcessedYet")
        expect.equal(#threads, 2)
        -- The grants of the game, in this thread again, are still receipts for the core.
        expect.equal(a.receipts.processAsync(bench.receipt("r2")), "PurchaseGranted")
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
            a.store.apply(USER, a.grantCoins, { purchaseId = receipt.PurchaseId, coins = 10 })
            coroutine.yield()
            resumed.after = true
            return true
        end)
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("r1", 505)), "NotProcessedYet")
        expect.equal(a.saves(), 0, "no save for a grant that changed nothing")
        local held = a.wallet(USER)
        expect.equal(held and held.coins, 0)

        expect.equal(a.receipts.processAsync(bench.receipt("r2", 506)), "PurchaseGranted", "kept with what it changed")
        expect.equal(a.receipts.processAsync(bench.receipt("r2", 506)), "PurchaseGranted")
        expect.equal(bench.granted("r2"), 1, "granted once, never again on a replay")
        expect.equal(resumed, { before = false, after = false }, "the rest of a yielding grant never runs")
        expect.truthy(anyHasText(bench.world.warnings, "yielded"), "the yield is reported")
    end)

    -- A server that sells a gift for a friend (design 11.2): the grant sends a letter with an empty
    -- debit, so its only change is the outbox entry and the `sent` counter of the buyer, two zones.
    local function giftServer(
        bench: ModuleBenchTypes.ReceiptBench,
        job: string,
        raises: boolean,
        ran: { count: number }
    )
        local server = bench.server(job)
        local store = server.store
        local letters = store.slice({ key = "letters", default = { count = 0 } })
        local write = letters.operation({
            name = "Letters.write",
            run = function(data: { count: number }, _: nil): ({ count: number }?, nil)
                return data, nil
            end,
        })
        local receive = letters.operation({
            name = "Letters.receive",
            run = function(data: { count: number }, _: nil): ({ count: number }?, nil)
                return { count = data.count + 1 }, nil
            end,
        })
        local inbox = createInbox(store)
        local gift = inbox.transfer({ name = "Letters.gift", debit = write, credit = receive })
        server.receipts.handleWith(GIFT, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            ran.count += 1
            inbox.send(receipt.PlayerId, FRIEND, gift, nil)
            if raises then
                error("the grant breaks after the gift left")
            end
            return true
        end)
        return server
    end

    -- How many letters the key of the buyer says were sent to the friend.
    -- How many entries the key says the player sent to the friend: the pair counts up from the
    -- creation of the key, in milliseconds (`firstSeq` of the inbox).
    local function sentInKey(bench: ModuleBenchTypes.ReceiptBench, server: ModuleBenchTypes.ReceiptBenchServer): number
        local name = server.store.nameOf(USER)
        local record = readRecord(bench.world.stored(name.store, name.key))
        local sent = asTable(record and record.zones.sent)
        local count = sent and sent[Kura.internal.hostOf(server.store).recordOf(FRIEND)]
        local info = server.store.info(USER)
        local created = info and info.created
        local first = if created then math.floor(created * 1000 + 0.5) else 0
        return if type(count) == "number" then count - first else 0
    end

    spec.test("a grant that sends a gift and then raises keeps its purchase id: one gift", function(expect)
        local bench = createReceiptBench()
        local ran = { count = 0 }
        local a = giftServer(bench, "a", true, ran)
        a.load(USER)
        expect.equal(a.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted", "the entry is a change")
        expect.equal(a.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        expect.equal(ran.count, 1, "the replayed receipt does not send the gift again")
        expect.equal(sentInKey(bench, a), 1)
        local _, receipts = bench.stored(USER)
        expect.truthy(readNumbers(receipts).g1 ~= nil, "the purchase id is in the key")
    end)

    spec.test("the save a gift asks in its grant carries the purchase id: one grant after a crash", function(expect)
        local bench = createReceiptBench()
        local ran = { count = 0 }
        local a = giftServer(bench, "a", false, ran)
        a.load(USER)
        a.hold(true)
        local answer: ReceiptTypes.Answer? = nil
        coroutine.wrap(function()
            answer = a.receipts.processAsync(bench.receipt("g1", GIFT))
        end)()
        expect.equal(answer, nil, "the receipt waits for its save")
        -- The first write leaves: the one `inbox.send` asked while the grant ran.
        a.resume()
        expect.equal(sentInKey(bench, a), 1, "the gift is in the key")
        local _, receipts = bench.stored(USER)
        expect.truthy(readNumbers(receipts).g1 ~= nil, "with its purchase id")
        -- The server crashes before the second write; the platform replays the receipt elsewhere.
        bench.world.stop("a")
        local b = giftServer(bench, "b", false, ran)
        expect.truthy(b.load(USER), "the record is taken over")
        expect.equal(b.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        expect.equal(ran.count, 1, "never granted twice")
        expect.equal(sentInKey(bench, b), 1)
    end)

    spec.test(
        "a grant that changes the record of another instance is refused, so a crash loses nothing",
        function(expect)
            -- Review m145, point 3: the players' store sells a product whose grant changes a world of
            -- the worlds' store. The purchase id goes in the buyer's record, and the change in the world:
            -- no one write carries both, so the server could crash between the two saves.
            local world = createMemoryWorld()
            local services = world.server("job")
            local players = createStore({ services = services, storeName = "players" })
            local worlds = createStore({ services = services, storeName = "worlds" })
            type Treasury = { gold: number }
            local treasury = worlds.slice<<Treasury>>({ key = "treasury", default = { gold = 0 } })
            local fund = treasury.operation({
                name = "Treasury.fund",
                run = function(data, amount: number): (Treasury?, nil)
                    return { gold = data.gold + amount }, nil
                end,
            })
            local receipts = createReceipts(players)
            receipts.handleWith(GIFT, function(_: ReceiptTypes.ReceiptInfo): boolean
                return worlds.apply(WORLD, fund, 100).ok
            end)
            expect.truthy(players.loadAsync(USER).ok)
            expect.truthy(worlds.loadAsync(WORLD).ok)

            local answer = receipts.processAsync({ PurchaseId = "r1", PlayerId = USER, ProductId = GIFT })
            expect.equal(answer, "NotProcessedYet", "never acknowledged: the change of the world is in no write")
            local held = worlds.read(WORLD, treasury)
            expect.equal(if held then held.gold else nil, 0, "the world was not changed")
            expect.truthy(anyHasText(world.warnings, "another instance"), "the refusal says why")
            -- The server crashes right after the answer: the platform asks again on the next server.
            world.stop("job")
            local name = players.nameOf(USER)
            local record = readRecord(world.stored(name.store, name.key))
            expect.equal(record and readNumbers(record.zones.receipts)["r1"], nil, "no purchase id kept")
            local worldName = worlds.nameOf(WORLD)
            local worldRecord = readRecord(world.stored(worldName.store, worldName.key))
            local storedTreasury = asTable(worldRecord and worldRecord.data.treasury)
            local gold = if storedTreasury then storedTreasury.gold else 0
            expect.equal(gold, if answer == "PurchaseGranted" then 100 else 0, "an acknowledged grant is stored")
        end
    )
end
