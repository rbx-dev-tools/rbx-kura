local SpecTypes = require("../../../bench/spec/SpecTypes")
local StandinFormat = require("../../../bench/standin/StandinFormat")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local atWrite = require("../../../bench/transactions/atWrite")
local balance = require("../../../bench/transactions/heldCoins")
local decision = require("../../../bench/transactions/storedDecision")
local holds = require("../../../bench/transactions/heldItem")
local runOnTradeStage = require("../../../bench/transactions/runOnTradeStage")
local start = require("../../../bench/transactions/startPair")
local stored = require("../../../bench/transactions/storedPlayer")

local PLAYERS, DECISIONS = StandinFormat.PLAYER_STORE, TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002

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
            expect.equal(c.base.standin.counters["transactions.loadResolved"], 1)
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
            expect.equal(c.base.standin.apply(SELLER, "Bag.drop", { id = item }).ok, true)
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
            -- The write that takes the record over lands; the next one, the resolve, fails.
            atWrite(stage, "C", PLAYERS, 1, function()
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
            expect.equal(c.base.standin.counters["transactions.loadUnresolved"], 1)
            stage.join(c, SELLER)
            assert(stage.joined(c, SELLER, 50), "not loaded")
            expect.equal(holds(c, SELLER, item), true)
        end)
    end)
end
