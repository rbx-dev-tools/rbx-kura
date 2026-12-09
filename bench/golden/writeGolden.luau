-- The golden cases of this version (requirement A35), each played on a new memory world by the
-- golden build (`declareGolden`), with its keys as the data store holds them after and what a
-- load must read from them: a released record of several slices, one a crashed server left held,
-- one an older build wrote before the migration of `level`, and two records that used the modules
-- (design 38.5). `lune run golden -- --write` writes them to `bench/golden/records/`.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local ReceiptTypes = require("../../modules/receipts/ReceiptTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local awaitGolden = require("./awaitGolden")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local declareGolden = require("./declareGolden")
local deepCopy = require("../../src/libraries/deepCopy")
local encodeSnapshot = require("../../src/testing/encodeSnapshot")
local readGolden = require("./readGolden")

local PLAYER, FRIEND = GoldenFormat.PLAYER, GoldenFormat.FRIEND

local function keysOf(
    world: TestingTypes.MemoryWorld,
    golden: GoldenTypes.Golden,
    ids: { KuraTypes.Id }
): { GoldenTypes.Key }
    local keys: { GoldenTypes.Key } = {}
    for _, id in ids do
        local name = golden.store.nameOf(id)
        table.insert(
            keys,
            { store = name.store, key = name.key, value = encodeSnapshot(world.stored(name.store, name.key)) }
        )
    end
    return keys
end

local function read(id: KuraTypes.Id, slice: string, value: unknown): GoldenTypes.Read
    return { id = tostring(id), slice = slice, value = deepCopy(value) }
end

-- The changes of a played record: coins earned, an item bought and the starter sold, settings
-- changed, a level reached, a badge whose image is stored as bytes.
local function play(golden: GoldenTypes.Golden): { GoldenTypes.Read }
    local store = golden.store
    assert(store.loadAsync(PLAYER).ok, "the golden player loads")
    golden.coins.update(PLAYER, function(_: GoldenTypes.Coins): GoldenTypes.Coins?
        return { balance = 120 }
    end)
    golden.bag.update(PLAYER, function(_: GoldenTypes.Bag): GoldenTypes.Bag?
        return { owned = { sword = true }, items = { "potion", "map" } }
    end)
    golden.settings.update(PLAYER, function(_: GoldenTypes.Settings): GoldenTypes.Settings?
        return { music = false, volume = 2 }
    end)
    golden.badge.update(PLAYER, function(_: GoldenTypes.Badge): GoldenTypes.Badge?
        return { stars = 3, image = "png" }
    end)
    return {
        read(PLAYER, "coins", store.read(PLAYER, golden.coins)),
        read(PLAYER, "bag", store.read(PLAYER, golden.bag)),
        read(PLAYER, "settings", store.read(PLAYER, golden.settings)),
        read(PLAYER, "badge", store.read(PLAYER, golden.badge)),
    }
end

-- The record of the golden player and of a friend, after every module stored its zone in them: a
-- product bought (receipts), an order of support applied (orders), a trade of coins applied and
-- one aborted (transactions), a transfer sent and one received (inbox), on one server, then both released. The reads: the
-- trades each keeps, the purchase and the order delivered again and granted once, and a new
-- transfer that lands (`readGolden`).
local function playModules(world: TestingTypes.MemoryWorld, golden: GoldenTypes.Golden): { GoldenTypes.Read }
    local store = golden.store
    local function run(what: string, call: () -> boolean)
        local ok = false
        assert(awaitGolden(world, golden, function()
            ok = call()
        end) and ok, what)
    end
    for _, id in { PLAYER, FRIEND } do
        run(`{id} loads`, function(): boolean
            return store.loadAsync(id).ok
        end)
    end
    run("the purchase is granted", function(): boolean
        local receipt: ReceiptTypes.ReceiptInfo =
            { PurchaseId = GoldenFormat.PURCHASE_ID, PlayerId = PLAYER, ProductId = GoldenFormat.PRODUCT }
        return golden.receipts.processAsync(receipt) == "PurchaseGranted"
    end)
    run("the order is placed", function(): boolean
        local amount: GoldenTypes.Amount = { amount = GoldenFormat.ORDER_COINS }
        return golden.orders.applyAsync(PLAYER, GoldenFormat.ORDER_ID, golden.earn, amount, { by = "support" }).ok
    end)
    run("the order is applied", function(): boolean
        -- The first write sees the order and applies it, the second records it done.
        local seen, done = store.saveAsync(PLAYER), store.saveAsync(PLAYER)
        return seen == "Saved" and done == "Saved"
    end)
    local traded: GoldenTypes.Amount = { amount = GoldenFormat.TRADE_COINS }
    run("the trade is done", function(): boolean
        local trade = golden.transactions.transact({
            golden.transactions.step(PLAYER, golden.give, traded),
            golden.transactions.step(FRIEND, golden.earn, traded),
        })
        return trade.awaitAsync().ok
    end)
    -- The prepare of the friend fails: the second trade is aborted, and kept as such.
    world.failNext("UpdateAsync", store.nameOf(FRIEND).key, "before")
    run("the second trade is aborted", function(): boolean
        local trade = golden.transactions.transact({
            golden.transactions.step(PLAYER, golden.give, traded),
            golden.transactions.step(FRIEND, golden.earn, traded),
        })
        return not trade.awaitAsync().ok
    end)
    local gift: GoldenTypes.Amount = { amount = GoldenFormat.GIFT_COINS }
    for _, pair in { { PLAYER, FRIEND }, { FRIEND, PLAYER } } do
        golden.inbox.send(pair[1], pair[2], golden.gift, gift)
        world.advance(GoldenFormat.GIFT_SECONDS)
    end
    local coins = GoldenFormat.PRODUCT_COINS + GoldenFormat.ORDER_COINS - GoldenFormat.TRADE_COINS
    local player, friend = store.read(PLAYER, golden.coins), store.read(FRIEND, golden.coins)
    assert(player ~= nil and player.balance == coins, "every module moved the player's coins once")
    assert(friend ~= nil and friend.balance == GoldenFormat.TRADE_COINS, "and the friend's")
    for _, id in { PLAYER, FRIEND } do
        run(`{id} is released`, function(): boolean
            return store.releaseAsync((assert(store.sessionOf(id), "held"))) == "Saved"
        end)
    end
    return {
        read(PLAYER, "trades", readGolden(world, golden, PLAYER, "trades")),
        read(PLAYER, "receipts.again", "PurchaseGranted"),
        read(PLAYER, "orders.again", { ok = false, reason = "Duplicate", detail = "AlreadyDone" }),
        read(PLAYER, "coins", { balance = coins }),
        read(FRIEND, "trades", readGolden(world, golden, FRIEND, "trades")),
        read(FRIEND, "gift.again", { balance = GoldenFormat.TRADE_COINS + GoldenFormat.GIFT_COINS }),
    }
end

local function writeGolden(): { GoldenTypes.Case }
    local cases: { GoldenTypes.Case } = {}
    local function add(case: GoldenTypes.Case)
        table.insert(cases, case)
    end

    local world = createMemoryWorld()
    local golden = declareGolden(world, "job-a", false)
    local reads = play(golden)
    assert(golden.store.releaseAsync((assert(golden.store.sessionOf(PLAYER), "held"))) == "Saved", "released")
    add({
        name = "released",
        about = "a record of several slices (valuables, a dictionary of items with one sold, reconcile, a serializer), released",
        keys = keysOf(world, golden, { PLAYER }),
        reads = reads,
    })

    world = createMemoryWorld()
    golden = declareGolden(world, "job-a", false)
    reads = play(golden)
    assert(golden.store.saveAsync(PLAYER) == "Saved", "saved")
    world.stop("job-a")
    add({
        name = "held",
        about = "the same record saved by a server that then crashed: its session is still held in the key",
        keys = keysOf(world, golden, { PLAYER }),
        reads = reads,
    })

    world = createMemoryWorld()
    golden = declareGolden(world, "job-a", true)
    local legacyLevel = assert(golden.legacyLevel, "the legacy build declares the old level")
    assert(golden.store.loadAsync(PLAYER).ok, "the legacy player loads")
    legacyLevel.update(PLAYER, function(_: number): number?
        return 7
    end)
    assert(golden.store.releaseAsync((assert(golden.store.sessionOf(PLAYER), "held"))) == "Saved", "released")
    add({
        name = "migration",
        about = "written by the build before the migration of level, which stored it as a bare number",
        keys = keysOf(world, golden, { PLAYER }),
        reads = { read(PLAYER, "level", { level = 7 }) },
    })

    world = createMemoryWorld()
    golden = declareGolden(world, "job-a", false)
    reads = playModules(world, golden)
    add({
        name = "modules",
        about = "two records that traded, bought a product, sent and received a transfer and were given an order",
        keys = keysOf(world, golden, { PLAYER, FRIEND }),
        reads = reads,
    })

    return cases
end

return writeGolden
