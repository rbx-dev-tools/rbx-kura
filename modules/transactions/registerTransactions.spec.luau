local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TradeFormat = require("../../bench/transactions/TradeFormat")
local TransactionFormat = require("./TransactionFormat")
local TransferFormat = require("../../bench/transfers/TransferFormat")
local atWrite = require("../../bench/transactions/atWrite")
local balance = require("../../bench/transactions/heldCoins")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createStore = require("../../src/core/store/createStore")
local createTransactionBench = require("../../bench/modules/createTransactionBench")
local createTransactions = require("./createTransactions")
local holds = require("../../bench/transactions/heldItem")
local runOnTradeStage = require("../../bench/transactions/runOnTradeStage")
local safeRun = require("../../src/libraries/safeRun")
local start = require("../../bench/transactions/startPair")
local stored = require("../../bench/transactions/storedPlayer")

local PLAYERS, DECISIONS = TransferFormat.PLAYER_STORE, TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002
local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a trade moves the item and the coins in both keys, and its decision key is removed", function(expect)
        local item, id = "", ""
        local world = runOnTradeStage(1, function(stage)
            local a = stage.node("A")
            item = start(stage, a)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            id = trade.pending.id
            expect.equal(trade.pending.status(), "pending")
            stage.sleep(3)
            expect.equal(trade.pending.status(), "done")
            expect.equal(balance(a, SELLER), 30)
            expect.equal(balance(a, BUYER), 70)
            expect.equal(holds(a, SELLER, item), false)
            expect.equal(holds(a, BUYER, item), true)
            stage.sleep(2)
        end)
        local sellerCoins, sellerHas, sellerZone = stored(world, SELLER, item)
        local buyerCoins, buyerHas, buyerZone = stored(world, BUYER, item)
        expect.equal({ sellerCoins, buyerCoins }, { 30, 70 })
        expect.equal({ sellerHas, buyerHas }, { false, true })
        expect.equal(sellerZone.pending, nil)
        expect.equal(sellerZone.resolved[id], { outcome = "applied", n = 1 })
        expect.equal(buyerZone.resolved[id], { outcome = "applied", n = 1 })
        expect.equal(world.backend.keys(DECISIONS), {}, "the decision key is removed")
    end)

    spec.test("until the decision the data is untouched and the slices are reserved", function(expect)
        runOnTradeStage(2, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            local second = stage.mintItem(a, SELLER)
            assert(second ~= nil, "no item")
            local transactions = a.transactions
            assert(transactions ~= nil, "no module")
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            expect.equal(holds(a, SELLER, item), true, "the current state stays in memory")
            expect.equal(balance(a, BUYER), 100)
            expect.equal(transactions.busy(SELLER, "bag"), true)
            expect.equal(transactions.busy(SELLER, "mail"), false, "the other slices keep working")
            expect.equal(transactions.busy(1003, nil), false)
            local core = a.base.core
            expect.equal(core.apply(SELLER, "Bag.give", { id = second }).reason, "Busy")
            expect.equal(core.apply(BUYER, "Coins.giveGift", { id = "g", amount = 1 }).reason, "Busy")
            expect.equal(core.apply(BUYER, "Coins.mint", 5).reason, "Busy", "a credit changes the slice too")
            expect.equal(core.apply(SELLER, "Bag.drop", { id = second }).reason, "Busy", "no value moves")
            local other = stage.trade(a, SELLER, BUYER, second, 10)
            assert(other ~= nil, "no trade")
            expect.equal(other.pending.status(), "failed", "one transaction at a time per record")
            expect.equal(other.pending.awaitAsync(), { ok = false, reason = "Busy", detail = "player/u1001" })
            stage.sleep(3)
            expect.equal(trade.pending.status(), "done")
            expect.equal(balance(a, BUYER), 70)
            expect.equal(core.apply(BUYER, "Coins.mint", 5).ok, true)
            expect.equal(transactions.busy(SELLER, "bag"), false)
            expect.equal(core.apply(SELLER, "Bag.give", { id = second }).ok, true)
        end)
    end)

    spec.test(
        "a trade is refused at once, with nothing written, when a step or a record cannot take it",
        function(expect)
            local world = runOnTradeStage(3, function(stage)
                local a = stage.node("A")
                local item = start(stage, a)
                local writes = #stage.world.history.events
                local poor = stage.trade(a, SELLER, BUYER, item, 500)
                local absent = stage.trade(a, SELLER, 1003, item, 5)
                local wrong = stage.trade(a, BUYER, SELLER, item, 5)
                assert(poor ~= nil and absent ~= nil and wrong ~= nil, "no trade")
                expect.equal(poor.pending.result(), { ok = false, reason = "Refused", detail = "NotEnough" })
                expect.equal(absent.pending.result(), { ok = false, reason = "NotLoaded", detail = "player/u1003" })
                -- The seller is the first participant, and has no coins to pay with.
                expect.equal(wrong.pending.result(), { ok = false, reason = "Refused", detail = "NotEnough" })
                local transactions = a.transactions
                assert(transactions ~= nil, "no module")
                expect.equal(transactions.transact({}).result(), { ok = false, reason = "Invalid" })
                expect.equal(transactions.busy(SELLER, nil), false, "nothing is reserved")
                expect.equal(#stage.world.history.events, writes, "nothing was written")
                stage.sleep(1)
            end)
            expect.equal(world.backend.keys(DECISIONS), {})
        end
    )

    spec.test("a prepare that fails aborts the trade: nothing changes and both keys record it", function(expect)
        local item, id = "", ""
        local world = runOnTradeStage(4, function(stage)
            local a = stage.node("A")
            item = start(stage, a)
            -- The second prepare, of the buyer, fails before it is written.
            stage.world.faults.add({
                kind = "error",
                op = "UpdateAsync",
                server = "A",
                store = PLAYERS,
                key = "u1002",
                count = 1,
            })
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            id = trade.pending.id
            stage.sleep(4)
            expect.equal(trade.pending.awaitAsync(), { ok = false, reason = "Aborted", detail = "PrepareFailed" })
            expect.equal(holds(a, SELLER, item), true)
            expect.equal(balance(a, BUYER), 100)
            local transactions = a.transactions
            assert(transactions ~= nil, "no module")
            expect.equal(transactions.busy(SELLER, "bag"), false, "the reservation ended")
            stage.sleep(2)
        end)
        local sellerCoins, sellerHas, sellerZone = stored(world, SELLER, item)
        local buyerCoins, buyerHas, buyerZone = stored(world, BUYER, item)
        expect.equal({ sellerCoins, buyerCoins }, { 0, 100 })
        expect.equal({ sellerHas, buyerHas }, { true, false })
        expect.equal(sellerZone.pending, nil, "the prepare that landed was dropped")
        expect.equal(sellerZone.resolved[id], { outcome = "aborted", n = 1 })
        expect.equal(buyerZone.resolved[id], { outcome = "aborted", n = 1 }, "recorded where the prepare never landed")
        expect.equal(world.backend.keys(DECISIONS), {}, "an abort is decided in the key, then removed")
    end)

    spec.test(
        "a prepare that landed and raised is not trusted: the trade aborts and the prepare is dropped",
        function(expect)
            local item, id = "", ""
            local world = runOnTradeStage(5, function(stage)
                local a = stage.node("A")
                item = start(stage, a)
                stage.world.faults.add({
                    kind = "committedError",
                    op = "UpdateAsync",
                    server = "A",
                    store = PLAYERS,
                    key = "u1001",
                    count = 1,
                })
                local trade = stage.trade(a, SELLER, BUYER, item, 30)
                assert(trade ~= nil, "no trade")
                id = trade.pending.id
                stage.sleep(4)
                expect.equal(trade.pending.status(), "failed")
                stage.sleep(2)
            end)
            local _, sellerHas, sellerZone = stored(world, SELLER, item)
            local buyerCoins, _, buyerZone = stored(world, BUYER, item)
            expect.equal(sellerHas, true)
            expect.equal(buyerCoins, 100)
            expect.equal(sellerZone.pending, nil)
            expect.equal(sellerZone.resolved[id], { outcome = "aborted", n = 1 })
            expect.equal(buyerZone.resolved[id], nil, "its prepare was never sent: nothing is written there")
        end
    )

    spec.test("both records follow the decision in memory in one step, before any of them is saved", function(expect)
        runOnTradeStage(30, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            -- The resolve write of the first participant, the seller, takes three seconds.
            atWrite(stage, "A", DECISIONS, 1, function()
                stage.world.faults.add({
                    kind = "delay",
                    op = "UpdateAsync",
                    server = "A",
                    store = PLAYERS,
                    key = "u1001",
                    seconds = 3,
                    count = 1,
                })
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(1.5)
            expect.equal(trade.pending.status(), "pending")
            expect.equal(holds(a, SELLER, item), false)
            expect.equal(holds(a, BUYER, item), true, "the game never sees one side alone")
            expect.equal(balance(a, BUYER), 70)
            expect.equal(balance(a, SELLER), 30)
            stage.sleep(4)
            expect.equal(trade.pending.status(), "done")
        end)
    end)

    spec.test("the module refuses a core that does not keep changes away from a reserved slice", function(expect)
        local problem = safeRun(function()
            createTransactionBench(function(host: KuraTypes.Host)
                host.supports = function(hook: string): boolean
                    return hook ~= "changeBlocked"
                end
            end)
        end)
        local refusal =
            'transactions: this core does not call "changeBlocked" of a plug-in, which the module cannot do without\n'
        expect.equal(string.find(if problem then problem.traceback else "", refusal, 1, true), 1)
    end)

    spec.test("each limit of the config is checked against its range when the module is made", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("a"), storeName = "spec" })
        local function refused(config: () -> (), says: string)
            local problem = safeRun(config)
            local said = if problem then problem.traceback else ""
            expect.truthy(string.find(said, "transactions: ", 1, true) == 1, `refused at once: {said}`)
            expect.truthy(string.find(said, says, 1, true), `says what it takes: {said}`)
        end
        -- Dropped in the very write that records it: the record would answer Busy for the session.
        refused(function()
            createTransactions(store, { outcomesKept = 0 })
        end, 'the option "outcomesKept" takes a whole number from 1 to 100, not 0')
        refused(function()
            createTransactions(store, { outcomesKept = 2.5 })
        end, "takes a whole number from 1 to 100, not 2.5")
        refused(function()
            createTransactions(store, { maxParticipants = 0 })
        end, 'the option "maxParticipants" takes a whole number from 1 to 32')
        refused(function()
            createTransactions(store, { maxParticipants = 33 })
        end, "from 1 to 32, not 33")
        refused(function()
            createTransactions(store, { abortSeconds = -1 })
        end, 'the option "abortSeconds" takes a number from 1 to 300, not -1')
        refused(function()
            createTransactions(store, { abortSeconds = math.huge })
        end, "from 1 to 300, not inf")
        refused(function()
            createTransactions(store, { abortSeconds = 0 / 0 })
        end, "from 1 to 300, not ")
        -- Nothing was registered by a refused config: the module is still made on this instance.
        local transactions = createTransactions(store, { abortSeconds = 300, outcomesKept = 1, maxParticipants = 32 })
        expect.equal(transactions.busy(USER), false)
    end)

    spec.test("a record whose key holds a pending state takes no other transaction", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        bench.host.apply(session, "Coins.earn", 50, nil, "game")
        -- No hold here: the zone alone says so, as after a prepare whose coordinator is gone.
        local other = { id = "t7", participants = { session.record }, steps = {}, slices = {}, by = "b", at = 1 }
        bench.host.setZone(session, TransactionFormat.ZONE, { pending = other, resolved = {}, count = 0 })
        local refused = bench.transactions.transact({ bench.spend(USER, 5) })
        expect.equal(refused.result(), { ok = false, reason = "Busy", detail = session.record })
        bench.host.setZone(session, TransactionFormat.ZONE, { pending = { later = true }, resolved = {}, count = 0 })
        expect.equal(bench.transactions.transact({ bench.spend(USER, 5) }).status(), "failed", "nor one it cannot read")
        expect.equal(bench.calls.update, 0)
        bench.host.setZone(session, TransactionFormat.ZONE, nil)
        expect.equal(bench.transactions.transact({ bench.spend(USER, 5) }).result(), { ok = true })
        expect.equal(bench.balance(USER), 45)
    end)
end
