-- What the key of a record holds of its trades, for a tool (`transactions.listAsync`): the
-- outcomes it keeps, the oldest first, and the trade in the middle, read fresh on the memory world.
local SpecTypes = require("../../bench/spec/SpecTypes")
local TradeTypes = require("../../bench/transactions/TradeTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local createItemStore = require("../../bench/transactions/createItemStore")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createTransactions = require("./createTransactions")
local readRecord = require("../../src/core/record/readRecord")
local writeRecord = require("../../src/core/record/writeRecord")

local USER, FRIEND, STRANGER = 1234567890, 2345678901, 3456789012
local USER_KEY, FRIEND_KEY = "u1234567890", "u2345678901"

-- Loads `id` on `one` and gives it `items`.
local function hold(expect: SpecTypes.Expect, one: TradeTypes.ItemStore, id: number, items: { string })
    expect.truthy(one.store.loadAsync(id).ok, `loaded {id}`)
    for _, item in items do
        expect.truthy(one.store.apply(id, one.put, item).ok, `gave {item}`)
    end
end

-- The trades of `id` as "<id> <outcome>", the oldest first, or the reason of a refused read.
local function listed(transactions: TransactionTypes.Transactions, id: number): { string }
    local result = transactions.listAsync(id)
    if not result.ok then
        return { result.reason }
    end
    local lines: { string } = {}
    for _, trade in result.value.resolved do
        table.insert(lines, `{trade.id} {trade.outcome}`)
    end
    return lines
end

return function(spec: SpecTypes.Spec)
    spec.test("a record that never traded, and a key that does not exist, list nothing", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("job"), "Players")
        local transactions = createTransactions(players.store)
        hold(expect, players, USER, { "sword" })
        expect.equal(players.store.saveAsync(USER), "Saved")
        expect.equal(transactions.listAsync(USER), { ok = true, value = { resolved = {}, count = 0 } })
        expect.equal(transactions.listAsync(STRANGER), { ok = true, value = { resolved = {}, count = 0 } })
    end)

    spec.test("applied and aborted trades are listed in the order they were resolved", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("job"), "Players")
        local transactions = createTransactions(players.store)
        hold(expect, players, USER, { "sword", "shield" })
        hold(expect, players, FRIEND, {})
        local function give(item: string): string
            local trade = transactions.transact({
                transactions.step(USER, players.take, item),
                transactions.step(FRIEND, players.put, item),
            })
            world.advance(5)
            return trade.id
        end
        local first = give("sword")
        -- The prepare of the friend, the second participant in name order, fails: the user's
        -- record was prepared, and records the abort.
        world.failNext("UpdateAsync", FRIEND_KEY, "before")
        local second = give("shield")
        local third = give("shield")
        expect.equal(listed(transactions, USER), { `{first} applied`, `{second} aborted`, `{third} applied` })
        local result = transactions.listAsync(USER)
        assert(result.ok, "listed")
        expect.equal(result.value.resolved[2], { id = second, outcome = "aborted", n = 2 })
        expect.equal(result.value.count, 3)
        expect.equal(result.value.pending, nil)
        expect.equal(players.holds(USER, "shield"), false, "the third trade moved the shield")
    end)

    spec.test("only the last outcomesKept are listed, the count keeps every one", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("job"), "Players")
        local transactions = createTransactions(players.store, { outcomesKept = 2 })
        hold(expect, players, USER, { "a", "b", "c" })
        hold(expect, players, FRIEND, {})
        local ids: { string } = {}
        for _, item in { "a", "b", "c" } do
            local trade = transactions.transact({
                transactions.step(USER, players.take, item),
                transactions.step(FRIEND, players.put, item),
            })
            world.advance(5)
            table.insert(ids, trade.id)
        end
        expect.equal(listed(transactions, USER), { `{ids[2]} applied`, `{ids[3]} applied` })
        local result = transactions.listAsync(FRIEND)
        assert(result.ok, "listed")
        expect.equal(#result.value.resolved, 2)
        expect.equal(result.value.count, 3)
    end)

    spec.test("a trade waiting for its decision is listed with its steps, as stored", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("A"), "Players")
        local transactions = createTransactions(players.store)
        hold(expect, players, USER, { "sword" })
        hold(expect, players, FRIEND, {})
        -- The decision cannot be written: both records stay prepared.
        for _ = 1, 8 do
            world.failNext("UpdateAsync", "A.1", "before")
        end
        local trade = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(USER, players.put, "gem"),
            transactions.step(FRIEND, players.put, "sword"),
        })
        world.advance(0.1)
        local result = transactions.listAsync(USER)
        assert(result.ok, "listed")
        local pending = result.value.pending
        assert(pending ~= nil, "a trade is pending")
        expect.equal(pending.id, trade.id)
        expect.equal(pending.participants, { `player/{USER_KEY}`, `player/{FRIEND_KEY}` })
        expect.equal(pending.steps, {
            { operation = "Players.take", args = "sword" },
            { operation = "Players.put", args = "gem" },
        })
        expect.equal(pending.by, "A")
        expect.equal(result.value.resolved, {})
        expect.equal(result.value.foreign, nil)
    end)

    spec.test("a pending trade another build stored is handed back as the key holds it", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("job"), "Players")
        local transactions = createTransactions(players.store)
        local loaded = players.store.loadAsync(USER)
        assert(loaded.ok, "not loaded")
        players.store.releaseAsync(loaded.value)
        local record = readRecord(world.stored("Players", USER_KEY))
        assert(record ~= nil, "no record")
        local foreign = { id = "t9", steps = "later" }
        record.zones[TransactionFormat.ZONE] = { pending = foreign, resolved = {}, count = 0 }
        world.put("Players", USER_KEY, writeRecord(record))
        local result = transactions.listAsync(USER)
        assert(result.ok, "listed")
        expect.equal(result.value.pending, nil)
        expect.equal(result.value.foreign, foreign)
    end)

    spec.test("a key that cannot be read or holds no record answers why", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("job"), "Players")
        local transactions = createTransactions(players.store)
        hold(expect, players, USER, {})
        expect.equal(players.store.saveAsync(USER), "Saved")
        world.failNext("GetAsync", USER_KEY, "before")
        local failed = transactions.listAsync(USER)
        expect.equal(if failed.ok then nil else failed.reason, "ReadFailed")
        world.put("Players", FRIEND_KEY, "not a record")
        expect.equal(listed(transactions, FRIEND), { "Corrupt" })
        local wrong = transactions.listAsync(-1)
        expect.equal(if wrong.ok then nil else wrong.reason, "Invalid")
    end)

    spec.test("a record another server holds is read all the same, with nothing written", function(expect)
        local world = createMemoryWorld()
        local players = createItemStore(world.server("A"), "Players")
        local transactions = createTransactions(players.store)
        hold(expect, players, USER, { "sword" })
        hold(expect, players, FRIEND, {})
        local trade = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(FRIEND, players.put, "sword"),
        })
        world.advance(5)

        local other = createItemStore(world.server("B"), "Players")
        local otherTransactions = createTransactions(other.store)
        local before = world.stored("Players", USER_KEY)
        expect.equal(listed(otherTransactions, USER), { `{trade.id} applied` })
        expect.equal(world.stored("Players", USER_KEY), before, "nothing written")
        expect.equal(players.holds(USER, "sword"), false, "server A still holds the record")
    end)
end
