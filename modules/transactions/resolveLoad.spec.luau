local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TradeFormat = require("../../bench/transactions/TradeFormat")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local TransferFormat = require("../../bench/transfers/TransferFormat")
local atWrite = require("../../bench/transactions/atWrite")
local balance = require("../../bench/transactions/heldCoins")
local createTransactionBench = require("../../bench/modules/createTransactionBench")
local decision = require("../../bench/transactions/storedDecision")
local holds = require("../../bench/transactions/heldItem")
local readRecord = require("../../src/core/record/readRecord")
local resolveLoad = require("./resolveLoad")
local runOnTradeStage = require("../../bench/transactions/runOnTradeStage")
local start = require("../../bench/transactions/startPair")
local stored = require("../../bench/transactions/storedPlayer")
local writeRecord = require("../../src/core/record/writeRecord")

local PLAYERS, DECISIONS = TransferFormat.PLAYER_STORE, TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002
local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a server that loads a prepared record writes the abort before it lifts the lock", function(expect)
        local item, id = "", ""
        local world = runOnTradeStage(6, function(stage)
            local a, c = stage.node("A"), stage.node("C")
            item = start(stage, a)
            -- The coordinator dies once both prepares are in the keys, before any decision.
            atWrite(stage, "A", PLAYERS, 2, function()
                a.server.crash()
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            id = trade.pending.id
            stage.sleep(2)
            local _, _, prepared = stored(stage.world, SELLER, item)
            local pending = prepared.pending
            assert(pending ~= nil, "the seller is not prepared")
            expect.equal(pending.id, id)
            expect.equal(pending.participants, { "player/u1001", "player/u1002" })
            expect.equal(pending.slices, { "bag", "coins" })
            expect.equal(decision(stage.world, id), nil, "nobody decided")

            stage.join(c, SELLER)
            assert(stage.joined(c, SELLER, 60), "not taken over")
            local decided = decision(stage.world, id)
            assert(decided ~= nil, "no decision")
            expect.equal(decided.state, "aborted")
            expect.equal(holds(c, SELLER, item), true, "the future state was dropped")
            stage.sleep(2)
            decided = decision(stage.world, id)
            assert(decided ~= nil, "the key was removed before every participant was resolved")
            expect.equal(decided.acknowledged, { ["player/u1001"] = true })

            stage.join(c, BUYER)
            assert(stage.joined(c, BUYER, 60), "not taken over")
            expect.equal(balance(c, BUYER), 100)
            stage.sleep(3)
            expect.equal(decision(stage.world, id), nil, "removed once both acknowledged")
            stage.sleep(11)
        end)
        local _, sellerHas, sellerZone = stored(world, SELLER, item)
        local _, _, buyerZone = stored(world, BUYER, item)
        expect.equal(sellerHas, true)
        expect.equal({ sellerZone.pending, buyerZone.pending }, {})
        expect.equal(sellerZone.resolved[id], { outcome = "aborted", n = 1 })
        expect.equal(buyerZone.resolved[id], { outcome = "aborted", n = 1 })
    end)

    spec.test("after a commit each next owner adopts the future state, and the key outlives them", function(expect)
        local item, id = "", ""
        local world = runOnTradeStage(7, function(stage)
            local a, c, d = stage.node("A"), stage.node("C"), stage.node("D")
            item = start(stage, a)
            -- The coordinator dies at the instant its commit is written.
            atWrite(stage, "A", DECISIONS, 1, function()
                a.server.crash()
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            id = trade.pending.id
            stage.sleep(2)
            local decided = decision(stage.world, id)
            assert(decided ~= nil, "no decision")
            expect.equal(decided.state, "committed")
            expect.equal(decided.by, a.server.jobId)

            stage.join(c, BUYER)
            assert(stage.joined(c, BUYER, 60), "not taken over")
            expect.equal(balance(c, BUYER), 70, "adopted before anything is served")
            expect.equal(holds(c, BUYER, item), true)
            local _, sellerHas, sellerZone = stored(stage.world, SELLER, item)
            expect.equal(sellerHas, true, "the seller is still prepared")
            expect.truthy(sellerZone.pending, "the seller is still prepared")
            stage.sleep(3)
            expect.truthy(decision(stage.world, id), "a commit marker outlives every prepared participant")

            stage.sleep(3600)
            stage.join(d, SELLER)
            assert(stage.joined(d, SELLER, 60), "not taken over")
            expect.equal(balance(d, SELLER), 30)
            expect.equal(holds(d, SELLER, item), false)
            stage.sleep(3)
            expect.equal(decision(stage.world, id), nil)
            stage.sleep(11)
        end)
        local sellerCoins, sellerHas, sellerZone = stored(world, SELLER, item)
        local buyerCoins, buyerHas, buyerZone = stored(world, BUYER, item)
        expect.equal({ sellerCoins, buyerCoins }, { 30, 70 })
        expect.equal({ sellerHas, buyerHas }, { false, true })
        expect.equal(sellerZone.resolved[id], { outcome = "applied", n = 1 })
        expect.equal(buyerZone.resolved[id], { outcome = "applied", n = 1 })
    end)

    spec.test(
        "a load fails while the decision store cannot be reached, and the record keeps its transaction",
        function(expect)
            runOnTradeStage(11, function(stage)
                local a, c = stage.node("A"), stage.node("C")
                local item = start(stage, a)
                atWrite(stage, "A", PLAYERS, 2, function()
                    a.server.crash()
                end)
                local trade = stage.trade(a, SELLER, BUYER, item, 30)
                assert(trade ~= nil, "no trade")
                stage.sleep(2)
                local heal =
                    stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "C", store = DECISIONS })
                stage.join(c, SELLER)
                expect.equal(stage.joined(c, SELLER, 80), false, "the load is refused")
                local _, sellerHas, sellerZone = stored(stage.world, SELLER, item)
                expect.equal(sellerHas, true)
                expect.truthy(sellerZone.pending, "given back with what its key held")
                heal()
                stage.join(c, SELLER)
                assert(stage.joined(c, SELLER, 80), "not loaded")
                expect.equal(holds(c, SELLER, item), true)
                stage.sleep(11)
            end)
        end
    )

    spec.test("an acquisition that landed and raised has no lease yet: it saves once, then adopts", function(expect)
        runOnTradeStage(14, function(stage)
            local a, c = stage.node("A"), stage.node("C")
            local item = start(stage, a)
            atWrite(stage, "A", DECISIONS, 1, function()
                a.server.crash()
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(2)
            -- The write that takes the buyer over lands, and its call raises.
            stage.world.faults.add({
                kind = "committedError",
                op = "UpdateAsync",
                server = "C",
                store = PLAYERS,
                key = "u1002",
                count = 1,
            })
            stage.join(c, BUYER)
            assert(stage.joined(c, BUYER, 80), "not loaded")
            expect.equal(c.base.core.counters["transactions.loadResolved"], 1)
            expect.equal(balance(c, BUYER), 70, "the debit waited for the lease, then was applied")
            expect.equal(holds(c, BUYER, item), true)
            local buyerCoins, buyerHas, buyerZone = stored(stage.world, BUYER, item)
            expect.equal(buyerCoins, 70)
            expect.equal(buyerHas, true)
            expect.equal(buyerZone.pending, nil)
        end)
    end)

    spec.test("a record resolved during its load is not reserved afterwards", function(expect)
        runOnTradeStage(15, function(stage)
            local a, c = stage.node("A"), stage.node("C")
            local item = start(stage, a)
            atWrite(stage, "A", PLAYERS, 2, function()
                a.server.crash()
            end)
            stage.trade(a, SELLER, BUYER, item, 30)
            stage.sleep(2)
            stage.join(c, SELLER)
            assert(stage.joined(c, SELLER, 80), "not loaded")
            local transactions = c.transactions
            assert(transactions ~= nil, "no module")
            expect.equal(transactions.busy(SELLER, "bag"), false)
            expect.equal(c.base.core.apply(SELLER, "Bag.drop", { id = item }).ok, true)
        end)
    end)

    spec.test("a load does not finish on a resolve write that was not saved", function(expect)
        runOnTradeStage(20, function(stage)
            local a, c = stage.node("A"), stage.node("C")
            local item = start(stage, a)
            atWrite(stage, "A", PLAYERS, 2, function()
                a.server.crash()
            end)
            stage.trade(a, SELLER, BUYER, item, 30)
            stage.sleep(2)
            -- The write that asks for the record and the one that takes it over land; the next
            -- one, the resolve, fails.
            atWrite(stage, "C", PLAYERS, 2, function()
                stage.world.faults.add({
                    kind = "error",
                    op = "UpdateAsync",
                    server = "C",
                    store = PLAYERS,
                    key = "u1001",
                    count = 1,
                })
            end)
            stage.join(c, SELLER)
            expect.equal(stage.joined(c, SELLER, 50), false, "the load is refused")
            expect.equal(c.base.core.counters["transactions.loadUnresolved"], 1)
            stage.join(c, SELLER)
            assert(stage.joined(c, SELLER, 50), "not loaded")
            expect.equal(holds(c, SELLER, item), true)
        end)
    end)

    spec.test("a pending state this build cannot read fails the load and stays in the key", function(expect)
        local bench = createTransactionBench()
        local name = bench.store.nameOf(USER)
        bench.store.releaseAsync(bench.load(USER))
        -- Another build stored a future state in a shape this one does not know.
        local foreign = { id = "t9", steps = "later", participants = { "player/u1" } }
        local record = readRecord(bench.world.stored(name.store, name.key))
        assert(record ~= nil, "no record")
        record.zones[TransactionFormat.ZONE] = { pending = foreign, resolved = {}, count = 0 }
        bench.world.put(name.store, name.key, writeRecord(record))

        local loaded = bench.store.loadAsync(USER)
        expect.equal(loaded.ok, false, "the record is not served")
        expect.equal(bench.world.counts["transactions.loadUnreadable"], 1)
        -- The cause, from the module, then the refused load, from the core (X8).
        expect.equal(#bench.world.warnings, 2)
        expect.equal(string.find(bench.world.warnings[1], "TradeUnreadable ", 1, true), 1)
        expect.equal(string.find(bench.world.warnings[2], "LoadFailed ", 1, true), 1)
        expect.equal(bench.calls.update, 0, "nothing is asked of a decision key it cannot name")
        local after = readRecord(bench.world.stored(name.store, name.key))
        assert(after ~= nil, "no record")
        expect.equal(after.meta.owner.sessionId, nil, "the record was given back")
        expect.equal(
            after.zones[TransactionFormat.ZONE],
            { pending = foreign, resolved = {}, count = 0 },
            "the write that gave it back carried the pending state untouched"
        )
    end)

    spec.test("a decision key this build cannot read fails the load and is never written over", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local future: TransactionTypes.Prepared = {
            id = "t1",
            participants = { session.record },
            steps = { { operation = "Coins.earn", args = 5 } },
            slices = { "coins" },
            by = "b",
            at = 1,
        }
        -- A commit a later build wrote, in a format this one does not know.
        local later = { format = 2, decision = { state = "committed", participants = { session.record } } }
        bench.keys.t1 = later
        local seen: { [string]: unknown } = {
            [TransactionFormat.ZONE] = { pending = future, resolved = {}, count = 0 },
        }
        expect.equal(resolveLoad(bench.state, bench.state.members[1], session, seen), false)
        expect.equal(bench.keys.t1, later, "the key holds what it held")
        expect.equal(bench.world.counts["transactions.decisionUnreadable"], 1)
        expect.equal(bench.world.counts["transactions.loadUndecided"], 1)
        local warning = bench.world.warnings[#bench.world.warnings]
        expect.truthy(string.find(warning, "t1 holds a value this build cannot read", 1, true), "and reported")
        expect.equal(bench.balance(USER), 0, "nothing applied")
        expect.equal(bench.state.holds[session.sessionId], nil)
    end)

    spec.test("a load never adopts the decision of other participants under the same id", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local future: TransactionTypes.Prepared = {
            id = "t1",
            participants = { session.record, "player/u2345678901" },
            steps = { { operation = "Coins.earn", args = 5 } },
            slices = { "coins" },
            by = "b",
            at = 1,
        }
        local theirs = { state = "committed", participants = { session.record }, acknowledged = {}, by = "c", at = 1 }
        bench.keys.t1 = theirs
        local seen: { [string]: unknown } = {
            [TransactionFormat.ZONE] = { pending = future, resolved = {}, count = 0 },
        }
        expect.equal(resolveLoad(bench.state, bench.state.members[1], session, seen), false)
        expect.equal(bench.keys.t1, theirs, "the key holds what it held")
        expect.equal(bench.world.counts["transactions.decisionMismatched"], 1)
        expect.equal(bench.balance(USER), 0, "nothing applied")
    end)

    spec.test("a session that ended during the save of a load is asked nothing more", function(expect)
        local held, tried, saves = true, 0, 0
        local bench = createTransactionBench(function(host: KuraTypes.Host)
            host.steps = function(_: KuraTypes.Session, _: { KuraTypes.NamedStep }): KuraTypes.Tried
                tried += 1
                return { ok = false, reason = "NotConfirmed", slices = {} }
            end
            -- The save answers, and the session no longer holds its record when it does.
            host.saveAsync = function(_: KuraTypes.Session): KuraTypes.SaveOutcome
                saves += 1
                held = false
                return "Saved"
            end
            host.isHeld = function(_: KuraTypes.Session): boolean
                return held
            end
        end)
        local session = bench.load(USER)
        local future: TransactionTypes.Prepared = {
            id = "t1",
            participants = { session.record },
            steps = { { operation = "Coins.spend", args = 5 } },
            slices = { "coins" },
            by = "b",
            at = 1,
        }
        bench.keys.t1 = { state = "committed", participants = { session.record }, acknowledged = {}, by = "b", at = 1 }
        local seen: { [string]: unknown } = {
            [TransactionFormat.ZONE] = { pending = future, resolved = {}, count = 0 },
        }
        expect.equal(resolveLoad(bench.state, bench.state.members[1], session, seen), false)
        expect.equal({ tried, saves }, { 1, 1 }, "no step and no write for a session that is gone")
        expect.equal(bench.state.holds[session.sessionId], nil)
        expect.equal(bench.world.counts["transactions.loadUnresolved"], 1)
    end)
end
