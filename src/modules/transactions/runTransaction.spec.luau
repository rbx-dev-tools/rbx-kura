local SpecTypes = require("../../../bench/spec/SpecTypes")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local TransactionFormat = require("./TransactionFormat")
local TransferFormat = require("../../../bench/transfers/TransferFormat")
local atWrite = require("../../../bench/transactions/atWrite")
local balance = require("../../../bench/transactions/heldCoins")
local decision = require("../../../bench/transactions/storedDecision")
local holds = require("../../../bench/transactions/heldItem")
local runOnTradeStage = require("../../../bench/transactions/runOnTradeStage")
local start = require("../../../bench/transactions/startPair")
local stored = require("../../../bench/transactions/storedPlayer")

local PLAYERS, DECISIONS = TransferFormat.PLAYER_STORE, TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002

return function(spec: SpecTypes.Spec)
    spec.test(
        "the result comes from the participants: a resolve that is not saved leaves it unresolved",
        function(expect)
            runOnTradeStage(8, function(stage)
                local a = stage.node("A")
                local item = start(stage, a)
                -- Once the commit is written, the writes of the seller fail for a while.
                atWrite(stage, "A", DECISIONS, 1, function()
                    stage.world.faults.add({
                        kind = "error",
                        op = "UpdateAsync",
                        server = "A",
                        store = PLAYERS,
                        key = "u1001",
                        count = 2,
                    })
                end)
                local trade = stage.trade(a, SELLER, BUYER, item, 30)
                assert(trade ~= nil, "no trade")
                local transactions = a.transactions
                assert(transactions ~= nil, "no module")
                stage.sleep(3)
                expect.equal(trade.pending.await(), { ok = false, reason = "Unresolved" })
                expect.equal(holds(a, BUYER, item), true, "both sides follow in memory at once")
                expect.equal(holds(a, SELLER, item), false)
                expect.equal(transactions.busy(SELLER, "bag"), false, "the steps are in memory: nothing is reserved")
                local state = a.state
                local host = a.base.core.host
                local session = host.sessionOf(host.recordOf(SELLER))
                local held = if state ~= nil and session ~= nil then state.holds[session.sessionId] else nil
                expect.equal(if held ~= nil then held.phase else nil, "asked", "and the hold stays until a saved write")
                expect.truthy(decision(stage.world, trade.pending.id), "the key stays until the seller is resolved")
                -- The next saves of the seller carry the resolution.
                stage.sleep(25)
                expect.equal(transactions.busy(SELLER, "bag"), false)
                local answered: string? = nil
                a.server.spawn(function()
                    answered = transactions.outcome(trade.pending.id, { SELLER, BUYER })
                end)
                stage.sleep(2)
                expect.equal(answered, "applied")
                expect.equal(decision(stage.world, trade.pending.id), nil, "acknowledged on its own, then removed")
                local _, sellerHas, sellerZone = stored(stage.world, SELLER, item)
                expect.equal(sellerHas, false)
                expect.equal(sellerZone.pending, nil)
            end)
        end
    )

    spec.test(
        "a decision store that cannot be reached leaves the trade unresolved and reserved, then decided",
        function(expect)
            runOnTradeStage(9, function(stage)
                local a = stage.node("A")
                local item = start(stage, a)
                local heal =
                    stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "A", store = DECISIONS })
                local trade = stage.trade(a, SELLER, BUYER, item, 30)
                assert(trade ~= nil, "no trade")
                local transactions = a.transactions
                assert(transactions ~= nil, "no module")
                stage.sleep(9)
                expect.equal(trade.pending.status(), "unresolved")
                expect.equal(transactions.busy(SELLER, "bag"), true)
                expect.equal(holds(a, SELLER, item), true, "nothing is applied without a decision")
                heal()
                stage.sleep(12)
                expect.equal(holds(a, BUYER, item), true, "the commit asked again was written")
                expect.equal(balance(a, SELLER), 30)
                expect.equal(transactions.busy(SELLER, "bag"), false)
                expect.equal(trade.pending.status(), "unresolved", "a result settles once")
                stage.sleep(3)
                expect.equal(decision(stage.world, trade.pending.id), nil)
            end)
        end
    )

    spec.test("past the abort timeout a coordinator that could not decide asks for the abort", function(expect)
        runOnTradeStage(10, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            local heal = stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "A", store = DECISIONS })
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(TransactionFormat.ABORT_SECONDS + 5)
            heal()
            stage.sleep(20)
            expect.equal(holds(a, SELLER, item), true)
            expect.equal(balance(a, BUYER), 100)
            local transactions = a.transactions
            assert(transactions ~= nil, "no module")
            expect.equal(transactions.busy(SELLER, "bag"), false)
            local answered: string? = nil
            a.server.spawn(function()
                answered = transactions.outcome(trade.pending.id, { SELLER, BUYER })
            end)
            stage.sleep(2)
            expect.equal(answered, "aborted")
        end)
    end)

    spec.test("the outcome of a trade is read from the keys by a server that holds neither record", function(expect)
        runOnTradeStage(16, function(stage)
            local a, c = stage.node("A"), stage.node("C")
            local item = start(stage, a)
            local done = stage.trade(a, SELLER, BUYER, item, 30)
            assert(done ~= nil, "no trade")
            stage.sleep(3)
            stage.world.faults.add({
                kind = "error",
                op = "UpdateAsync",
                server = "A",
                store = PLAYERS,
                key = "u1001",
                count = 1,
            })
            local aborted = stage.trade(a, BUYER, SELLER, item, 10)
            assert(aborted ~= nil, "no trade")
            stage.sleep(5)
            expect.equal(aborted.pending.status(), "failed")
            local transactions = c.transactions
            assert(transactions ~= nil, "no module")
            local answers: { string } = {}
            c.server.spawn(function()
                for _, id in { done.pending.id, aborted.pending.id, "never-started" } do
                    table.insert(answers, transactions.outcome(id, { SELLER, BUYER }) or "none")
                end
                -- A record nobody ever wrote says nothing, and the next one is asked.
                table.insert(answers, transactions.outcome(done.pending.id, { 1009, BUYER }) or "none")
                table.insert(answers, transactions.outcome(done.pending.id, { 1009 }) or "none")
            end)
            stage.sleep(5)
            expect.equal(answers, { "applied", "aborted", "none", "applied", "none" })
        end)
    end)

    spec.test(
        "a release that waits for the decision carries the abort, and the decision key goes after it",
        function(expect)
            runOnTradeStage(17, function(stage)
                local a = stage.node("A")
                local item = start(stage, a)
                -- The prepare of the buyer takes its time. Once the seller is prepared its player
                -- leaves: the release waits for the reserved slices, the abort comes (the seller
                -- may not let value out any more), and the release lands while its call raises.
                -- From then on every save of that session answers `Saved` without writing.
                stage.world.faults.add({
                    kind = "delay",
                    op = "UpdateAsync",
                    server = "A",
                    store = PLAYERS,
                    key = "u1002",
                    seconds = 0.7,
                    count = 1,
                })
                -- The release is the second write of A to the records; the fault is added as it
                -- commits, so it is the answer of the release that is lost.
                atWrite(stage, "A", PLAYERS, 1, function()
                    stage.leave(a, SELLER)
                end)
                atWrite(stage, "A", PLAYERS, 2, function()
                    stage.world.faults.add({
                        kind = "committedError",
                        op = "UpdateAsync",
                        server = "A",
                        store = PLAYERS,
                        key = "u1001",
                        count = 1,
                    })
                end)
                local trade = stage.trade(a, SELLER, BUYER, item, 30)
                assert(trade ~= nil, "no trade")
                stage.sleep(12)
                local _, sellerHas, sellerZone = stored(stage.world, SELLER, item)
                expect.equal(sellerHas, true)
                expect.equal(sellerZone.pending, nil, "the release wrote the abort it waited for")
                local recorded = sellerZone.resolved[trade.pending.id]
                expect.equal(if recorded ~= nil then recorded.outcome else nil, "aborted")
                expect.equal(trade.pending.status(), "unresolved", "the release had not landed at the report")
                expect.equal(decision(stage.world, trade.pending.id), nil, "both records are clean: the key goes")
                expect.equal(balance(a, BUYER), 100)
            end)
        end
    )

    spec.test("a commit decided while the release of a participant waits is applied by that release", function(expect)
        runOnTradeStage(20, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            -- Once both prepares are in, the commit takes two seconds to reach the service, and
            -- the seller leaves meanwhile: past the last check, before the decision is known.
            atWrite(stage, "A", PLAYERS, 2, function()
                stage.world.faults.add({
                    kind = "delay",
                    op = "UpdateAsync",
                    server = "A",
                    store = DECISIONS,
                    seconds = 2,
                    count = 1,
                })
                a.server.spawn(function()
                    a.server.sleep(0.5)
                    stage.leave(a, SELLER)
                end)
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(12)
            local sellerCoins, sellerHas, sellerZone = stored(stage.world, SELLER, item)
            expect.equal(sellerHas, false, "the release carried the steps")
            expect.equal(sellerCoins, 30)
            expect.equal(sellerZone.pending, nil)
            local recorded = sellerZone.resolved[trade.pending.id]
            expect.equal(if recorded ~= nil then recorded.outcome else nil, "applied")
            local _, buyerHas = stored(stage.world, BUYER, item)
            expect.equal(buyerHas, true)
            expect.equal(decision(stage.world, trade.pending.id), nil)
        end)
    end)

    spec.test("a commit that lands while the server closes is applied by the releases", function(expect)
        runOnTradeStage(21, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            atWrite(stage, "A", PLAYERS, 2, function()
                stage.world.faults.add({
                    kind = "delay",
                    op = "UpdateAsync",
                    server = "A",
                    store = DECISIONS,
                    seconds = 1,
                    count = 1,
                })
            end)
            atWrite(stage, "A", DECISIONS, 1, function()
                a.server.spawn(function()
                    a.server.shutdown()
                end)
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(12)
            local sellerCoins, sellerHas, sellerZone = stored(stage.world, SELLER, item)
            expect.equal(sellerHas, false, "the steps refused while closing would stay prepared")
            expect.equal(sellerCoins, 30)
            expect.equal(sellerZone.pending, nil)
            local _, buyerHas, buyerZone = stored(stage.world, BUYER, item)
            expect.equal(buyerHas, true)
            expect.equal(buyerZone.pending, nil)
        end)
    end)

    spec.test("a resolution asked while a save is on its way goes out with the next one", function(expect)
        runOnTradeStage(18, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            local session = a.base.sessions[SELLER]
            -- Once both prepares are in, a save of the seller leaves at once and takes two
            -- seconds: its snapshot is older than the decision, and it is saved after it.
            atWrite(stage, "A", PLAYERS, 2, function()
                stage.world.faults.add({
                    kind = "delay",
                    op = "UpdateAsync",
                    server = "A",
                    store = PLAYERS,
                    key = "u1001",
                    seconds = 2,
                    count = 1,
                })
                a.server.spawn(function()
                    a.base.core.save(session)
                end)
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(6)
            expect.equal(trade.pending.status(), "done")
            local transactions = a.transactions
            assert(transactions ~= nil, "no module")
            expect.equal(transactions.busy(SELLER, "bag"), false)
            local _, sellerHas, sellerZone = stored(stage.world, SELLER, item)
            expect.equal(sellerHas, false)
            expect.equal(sellerZone.pending, nil)
        end)
    end)

    spec.test("a coordinator that cannot decide stops asking once it holds none of the records", function(expect)
        runOnTradeStage(19, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "A", store = DECISIONS })
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(8)
            expect.equal(trade.pending.status(), "unresolved")
            stage.leave(a, SELLER)
            stage.leave(a, BUYER)
            stage.sleep(25)
            -- A shutdown has nothing to wait for any more.
            local beforeClose = a.plugin and a.plugin.beforeClose
            assert(beforeClose ~= nil, "no plug-in")
            local taken: number? = nil
            local before = stage.world.scheduler.now()
            a.server.spawn(function()
                beforeClose()
                taken = stage.world.scheduler.now() - before
            end)
            stage.sleep(6)
            expect.equal(taken, 0)
            local _, _, sellerZone = stored(stage.world, SELLER, item)
            expect.truthy(sellerZone.pending, "released with its pending state: the next owner decides")
        end)
    end)
end
