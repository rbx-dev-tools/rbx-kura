-- Trades across instances of one server (design 36): one module over a store of players, a store
-- of worlds and any other store, one call, all or nothing, on the memory world.
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TradeTypes = require("../../bench/transactions/TradeTypes")
local TransactionTypes = require("./TransactionTypes")
local asTable = require("../../src/libraries/asTable")
local countStoreCalls = require("../../bench/transactions/countStoreCalls")
local createItemStore = require("../../bench/transactions/createItemStore")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createStore = require("../../src/core/store/createStore")
local createTransactions = require("./createTransactions")
local loadAdvancing = require("../../bench/transactions/loadAdvancing")
local serializers = require("../../src/serializers/serializers")

local USER, FRIEND = 1234567890, 2345678901
local WORLD, CHEST, LOOT = "plot", "box", "table"

type Pending = KuraTypes.Pending<nil>

-- Loads `id` on `one` and gives it `items`.
local function hold(expect: SpecTypes.Expect, one: TradeTypes.ItemStore, id: KuraTypes.Id, items: { string })
    expect.truthy(one.store.loadAsync(id).ok, `loaded {id}`)
    for _, item in items do
        expect.truthy(one.store.apply(id, one.put, item).ok, `gave {item}`)
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a step whose arguments hold bytes that are not UTF-8 commits (a region file)", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local regions = createStore({ services = services, storeName = "Regions" })
        type Region = { file: string }
        local region = regions.slice<<Region>>({
            key = "region",
            default = { file = "" },
            serializer = serializers.record({ file = "" }, { file = serializers.bytes }),
        })
        local write = region.operation({
            name = "Regions.write",
            run = function(_, file: string): (Region?, nil)
                return { file = file }, nil
            end,
        })
        local transactions = createTransactions(players.store, { instances = { regions } })
        hold(expect, players, USER, {})
        expect.truthy(regions.loadAsync(WORLD).ok, "loaded the region")
        -- The frame of a zstd file starts with these bytes; 0xB5 alone is no UTF-8.
        local file = "\x28\xB5\x2F\xFD\x00\xFF\xC0\x80"
        expect.equal(utf8.len(file), nil, "the file is not UTF-8")

        local committed = transactions.transact({
            transactions.step(USER, players.put, "stone"),
            transactions.step(WORLD, write, file),
        })
        world.advance(5)
        expect.equal(committed.result(), { ok = true })
        local held = regions.read(WORLD, region)
        expect.equal(if held ~= nil then held.file == file else nil, true, "the region holds the file")
        expect.equal(players.holds(USER, "stone"), true)
    end)

    spec.test("one trade spans three instances, all or nothing, in one call", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local chests = createItemStore(services, "Chests")
        local transactions = createTransactions(players.store, { instances = { worlds.store, chests.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, {})
        hold(expect, chests, CHEST, { "gem" })

        -- The sword goes to the ground of the world, the gem from the chest to the player.
        local moved = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
            transactions.step(CHEST, chests.take, "gem"),
            transactions.step(USER, players.put, "gem"),
        })
        world.advance(5)
        expect.equal(moved.result(), { ok = true })
        expect.equal(
            { players.holds(USER, "sword"), worlds.holds(WORLD, "sword"), chests.holds(CHEST, "gem") },
            { false, true, false }
        )
        expect.equal(players.holds(USER, "gem"), true)
        expect.equal(world.stored("Players.decisions", moved.id), nil, "the decision key is removed")
        expect.equal(world.stored("Worlds.decisions", moved.id), nil, "one decision store: the first's")
    end)

    spec.test("four instances: a prepare that fails aborts every side", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local chests = createItemStore(services, "Chests")
        local loot = createItemStore(services, "Loot")
        local transactions =
            createTransactions(players.store, { instances = { worlds.store, chests.store, loot.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, { "stone" })
        hold(expect, chests, CHEST, { "gem" })
        hold(expect, loot, LOOT, { "crown" })
        local function all(): Pending
            return transactions.transact({
                transactions.step(USER, players.take, "sword"),
                transactions.step(WORLD, worlds.take, "stone"),
                transactions.step(CHEST, chests.take, "gem"),
                transactions.step(LOOT, loot.take, "crown"),
                transactions.step(USER, players.put, "crown"),
                transactions.step(LOOT, loot.put, "gem"),
                transactions.step(CHEST, chests.put, "stone"),
                transactions.step(WORLD, worlds.put, "sword"),
            })
        end

        -- The prepare of the loot table, the last participant in name order, fails.
        world.failNext("UpdateAsync", "wtable", "before")
        local failed = all()
        world.advance(5)
        local result = failed.result()
        expect.equal(result and not result.ok and result.reason, "Aborted")
        expect.equal({
            players.holds(USER, "sword"),
            worlds.holds(WORLD, "stone"),
            chests.holds(CHEST, "gem"),
            loot.holds(LOOT, "crown"),
        }, { true, true, true, true }, "nothing moved anywhere")

        local moved = all()
        world.advance(5)
        expect.equal(moved.result(), { ok = true })
        expect.equal({
            players.holds(USER, "crown"),
            worlds.holds(WORLD, "sword"),
            chests.holds(CHEST, "stone"),
            loot.holds(LOOT, "gem"),
        }, { true, true, true, true }, "every side moved")
    end)

    spec.test("the participants of other instances are named with their store", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local transactions = createTransactions(players.store, { instances = { worlds.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, {})
        -- The removal of the key fails: the decision stays to be read.
        for _ = 1, 20 do
            world.failNext("RemoveAsync", "job.1", "before")
        end
        local moved = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
        })
        world.advance(5)
        expect.equal(moved.result(), { ok = true })
        local decision = asTable(world.stored("Players.decisions", moved.id))
        expect.equal(
            if decision then decision.participants else nil,
            { "Worlds:world/wplot", "player/u1234567890" },
            "the first instance keeps the record name; another prefixes its store name"
        )
        expect.equal(transactions.outcomeAsync(moved.id, { WORLD }), "applied", "asked by an id of another instance")
    end)

    spec.test("each step goes to the instance that declares its operation", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        -- Two stores keyed by user id that declare the same operations, and a third.
        local players = createItemStore(services, "Players", "Item")
        local bank = createItemStore(services, "Bank", "Item")
        local worlds = createItemStore(services, "Worlds")
        local transactions = createTransactions(players.store, { instances = { bank.store, worlds.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, { "stone" })

        -- The bank does not hold the player: the step goes to the players' store.
        local moved = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
        })
        world.advance(5)
        expect.equal(moved.result(), { ok = true })

        -- Both stores that declare the operation hold the player: truly ambiguous.
        hold(expect, bank, USER, {})
        local ambiguous = transactions.transact({
            transactions.step(USER, players.put, "stone"),
            transactions.step(WORLD, worlds.take, "stone"),
        })
        expect.equal(ambiguous.result(), { ok = false, reason = "Invalid", detail = "Ambiguous" })

        -- An operation no instance declares, and a record no instance holds.
        local unknown: KuraTypes.OperationStep =
            { kind = "operation", id = WORLD, operation = "Nobody.put", args = "stone" }
        expect.equal(
            transactions.transact({ unknown }).result(),
            { ok = false, reason = "UnknownOperation", detail = "Nobody.put" }
        )
        local away = transactions.transact({
            transactions.step(WORLD, worlds.take, "stone"),
            transactions.step(FRIEND, players.put, "stone"),
        })
        local result = away.result()
        expect.equal(result and not result.ok and result.reason, "NotLoaded")
        expect.equal(worlds.holds(WORLD, "stone"), true)
    end)

    spec.test("a group is refused when an instance is named twice", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local function made(instances: { KuraTypes.Store }): string
            local config: TransactionTypes.Config = { instances = instances }
            local ok, message = pcall(createTransactions, players.store, config)
            return if ok then "made" else tostring(message)
        end
        expect.truthy(string.find(made({ players.store }), "twice", 1, true) ~= nil, "the first again")
        expect.truthy(string.find(made({ worlds.store, worlds.store }), "twice", 1, true) ~= nil, "a member twice")
    end)

    spec.test("without the group a record of another instance is not loaded for the module", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local transactions = createTransactions(players.store)
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, {})
        local moved = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
        })
        local result = moved.result()
        expect.equal(
            result and not result.ok and result.reason,
            "NotLoaded",
            "nothing changes for a game with one store"
        )
    end)

    spec.test("a world resolves at its load on another server, its coordinator gone", function(expect)
        local world = createMemoryWorld()
        local a = world.server("A")
        local players = createItemStore(a, "Players")
        local worlds = createItemStore(a, "Worlds")
        local transactions = createTransactions(players.store, { instances = { worlds.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, {})
        -- When the commit reaches the world's memory, the resolve writes of both records fail, and
        -- server A stops right after: the keys hold the trade prepared, under its commit.
        worlds.slice.changed(function(id: KuraTypes.Id)
            if id == WORLD then
                world.failNext("UpdateAsync", "wplot", "before")
                world.failNext("UpdateAsync", "u1234567890", "before")
            end
        end)
        local moved = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
        })
        world.advance(0.1)
        world.stop("A")
        local decision = asTable(world.stored("Players.decisions", moved.id))
        expect.equal(if decision then decision.state else nil, "committed", "decided before the stop")

        -- Server B runs the same group and loads the world alone, with no player: its instance of
        -- the worlds resolves it through the first instance's decision store.
        local b = world.server("B")
        local playersB = createItemStore(b, "Players")
        local worldsB = createItemStore(b, "Worlds")
        createTransactions(playersB.store, { instances = { worldsB.store } })
        expect.truthy(loadAdvancing(world, b, worldsB.store, WORLD, 120), "the world is taken over")
        expect.equal(worldsB.holds(WORLD, "sword"), true, "the world applied its side")
        expect.truthy(loadAdvancing(world, b, playersB.store, USER, 120), "the player too, later")
        expect.equal(playersB.holds(USER, "sword"), false, "the player applied its side")
        world.advance(5)
        expect.equal(world.stored("Players.decisions", moved.id), nil, "both acknowledged, the key removed")
    end)

    spec.test("a pending state of another group is never resolved through this one", function(expect)
        local world = createMemoryWorld()
        local a = world.server("A")
        local players = createItemStore(a, "Players")
        local worlds = createItemStore(a, "Worlds")
        local transactions = createTransactions(players.store, { instances = { worlds.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, {})
        -- The decision cannot be written: the trade stays prepared, and server A stops.
        for _ = 1, 8 do
            world.failNext("UpdateAsync", "A.1", "before")
        end
        transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
        })
        world.advance(0.1)
        world.stop("A")

        -- Server B runs a build where the worlds have a transactions module of their own: the
        -- world's name there is not among the participants, so its load refuses to resolve.
        local b = world.server("B")
        local worldsB = createItemStore(b, "Worlds")
        createTransactions(worldsB.store)
        expect.equal(loadAdvancing(world, b, worldsB.store, WORLD, 120), false, "the load fails")
        expect.truthy((world.counts["transactions.loadForeign"] or 0) > 0, "counted")
        expect.equal(world.stored("Worlds.decisions", "A.1"), nil, "no abort written in the wrong store")
    end)

    spec.test("busy sees a reservation on any instance of the group", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local players = createItemStore(services, "Players")
        local worlds = createItemStore(services, "Worlds")
        local transactions = createTransactions(players.store, { instances = { worlds.store } })
        hold(expect, players, USER, { "sword" })
        hold(expect, worlds, WORLD, {})
        world.failNext("UpdateAsync", "job.1", "before")
        local moved = transactions.transact({
            transactions.step(USER, players.take, "sword"),
            transactions.step(WORLD, worlds.put, "sword"),
        })
        expect.equal(transactions.busy(WORLD, "items"), true, "reserved from step 0")
        world.advance(10)
        expect.equal(moved.result(), { ok = true })
        expect.equal(transactions.busy(WORLD, "items"), false)
    end)

    spec.test("forty items in one trade cost the writes of one item", function(expect)
        -- Design 36.9: the writes of a trade depend on its participants, never on its steps.
        local function writesOf(count: number): TradeTypes.CallCounts
            local world = createMemoryWorld()
            local services, counts = countStoreCalls(world.server("job"))
            local players = createItemStore(services, "Players")
            local worlds = createItemStore(services, "Worlds")
            local transactions = createTransactions(players.store, { instances = { worlds.store } })
            local items: { string } = {}
            for n = 1, count do
                table.insert(items, `item{n}`)
            end
            hold(expect, players, USER, items)
            hold(expect, worlds, WORLD, {})
            table.clear(counts)
            local steps: { KuraTypes.OperationStep } = {}
            for _, item in items do
                table.insert(steps, transactions.step(USER, players.take, item))
                table.insert(steps, transactions.step(WORLD, worlds.put, item))
            end
            local moved = transactions.transact(steps)
            world.advance(1)
            expect.equal(moved.result(), { ok = true })
            expect.equal(worlds.holds(WORLD, items[count]), true)
            return table.clone(counts)
        end
        local one, forty = writesOf(1), writesOf(40)
        expect.equal(forty, one, "the same calls, store by store")
        expect.equal(one, {
            Players = { UpdateAsync = 2 },
            ["Worlds.world"] = { UpdateAsync = 2 },
            ["Players.decisions"] = { UpdateAsync = 1, RemoveAsync = 1 },
        }, "a prepare and a resolve per participant, the decision and its removal")
    end)
end
