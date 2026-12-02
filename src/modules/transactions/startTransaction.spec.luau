local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local TransactionFormat = require("./TransactionFormat")
local TransferFormat = require("../../../bench/transfers/TransferFormat")
local atWrite = require("../../../bench/transactions/atWrite")
local balance = require("../../../bench/transactions/heldCoins")
local decision = require("../../../bench/transactions/storedDecision")
local holds = require("../../../bench/transactions/heldItem")
local operationNamed = require("../../../bench/libraries/operationNamed")
local runOnTradeStage = require("../../../bench/transactions/runOnTradeStage")
local start = require("../../../bench/transactions/startPair")
local stored = require("../../../bench/transactions/storedPlayer")

local PLAYERS, DECISIONS = TransferFormat.PLAYER_STORE, TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002

return function(spec: SpecTypes.Spec)
    spec.test("a closed switch refuses a trade at once, and one closed before the decision aborts it", function(expect)
        runOnTradeStage(21, function(stage)
            local closed: PlayerDataTypes.Reason? = "Closed"
            local asked: { string } = {}
            local a = stage.node("A", {
                allow = function(_: PlayerDataTypes.Session, channel: string): PlayerDataTypes.Reason?
                    table.insert(asked, channel)
                    return closed
                end,
            })
            local item = start(stage, a)
            local refused = stage.trade(a, SELLER, BUYER, item, 30)
            assert(refused ~= nil, "no trade")
            expect.equal(refused.pending.result(), { ok = false, reason = "Closed", detail = "player/u1001" })
            expect.equal(asked, { TransactionFormat.CHANNEL })

            closed = nil
            -- The switch goes off once the first prepare is in its key.
            atWrite(stage, "A", PLAYERS, 1, function()
                closed = "Closed"
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(4)
            expect.equal(trade.pending.result(), { ok = false, reason = "Aborted", detail = "Closed" })
            expect.equal(holds(a, SELLER, item), true)
            expect.equal(balance(a, BUYER), 100)
        end)
    end)

    spec.test("a closing server refuses new trades and aborts the one it was preparing", function(expect)
        runOnTradeStage(22, function(stage)
            local closing = false
            local a = stage.node("A", {
                host = function(host: PlayerDataTypes.Host)
                    host.closing = function(): boolean
                        return closing
                    end
                end,
            })
            local item = start(stage, a)
            atWrite(stage, "A", PLAYERS, 2, function()
                closing = true
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(4)
            expect.equal(trade.pending.result(), { ok = false, reason = "Aborted", detail = "Closing" })
            local late = stage.trade(a, SELLER, BUYER, item, 30)
            assert(late ~= nil, "no trade")
            expect.equal(late.pending.result(), { ok = false, reason = "Closing" })
            local _, sellerHas, sellerZone = stored(stage.world, SELLER, item)
            expect.equal(sellerHas, true)
            expect.equal(sellerZone.pending, nil, "nothing is left prepared")
        end)
    end)

    spec.test("a shutdown waits for the trades in flight, a few seconds at most", function(expect)
        runOnTradeStage(23, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            local beforeClose = a.plugin and a.plugin.beforeClose
            assert(beforeClose ~= nil, "no plug-in")
            local function closeTime(): number
                local taken: number? = nil
                local before = stage.world.scheduler.now()
                a.server.spawn(function()
                    beforeClose()
                    taken = stage.world.scheduler.now() - before
                end)
                stage.sleep(TransactionFormat.CLOSE_SECONDS + 3)
                assert(taken ~= nil, "beforeClose never returned")
                return taken
            end
            expect.near(closeTime(), 0, 0.05, "nothing in flight")

            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            local waited = closeTime()
            expect.truthy(waited > 0.2 and waited < 3, `it waited for the trade to end ({waited})`)
            expect.equal(trade.pending.status(), "done")

            -- A trade that cannot decide does not hold the shutdown longer than the limit.
            stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "A", store = DECISIONS })
            stage.trade(a, BUYER, SELLER, item, 10)
            expect.near(closeTime(), TransactionFormat.CLOSE_SECONDS, 0.3, "the limit")
        end)
    end)

    spec.test("a transaction over more records than the limit is refused", function(expect)
        runOnTradeStage(24, function(stage)
            local a = stage.node("A", { maxParticipants = 1 })
            local item = start(stage, a)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            expect.equal(trade.pending.result(), { ok = false, reason = "Invalid" })
            local transactions = a.transactions
            assert(transactions ~= nil, "no module")
            local alone = transactions.transact({
                transactions.step(BUYER, operationNamed("Coins.giveGift", "coins"), { id = "burn", amount = 5 }),
            })
            stage.sleep(3)
            expect.equal(alone.status(), "done", "one record is within the limit")
            expect.equal(balance(a, BUYER), 95)
        end)
    end)

    spec.test("nothing changes a reserved slice, so a committed step is still accepted", function(expect)
        runOnTradeStage(25, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            local core = a.base.core
            -- The decision is held on its way, and meanwhile the game tries to mark the sword as
            -- dropped: no value would leave, and `Bag.give` would then refuse a committed trade.
            stage.world.faults.add({
                kind = "delay",
                op = "UpdateAsync",
                server = "A",
                store = DECISIONS,
                seconds = 3,
                count = 1,
            })
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(1.5)
            expect.equal(core.apply(SELLER, "Bag.drop", { id = item }).reason, "Busy")
            stage.sleep(4)
            expect.equal(trade.pending.result(), { ok = true })
            expect.equal(core.counters["transactions.stuck"], nil)
            expect.equal(#core.warnings, 0)
            expect.equal({ balance(a, BUYER), balance(a, SELLER) }, { 70, 30 })
            expect.equal(holds(a, SELLER, item), false)
            expect.equal(decision(stage.world, trade.pending.id), nil)
            expect.equal(core.apply(BUYER, "Bag.drop", { id = item }).ok, true, "the reservation is over")
        end)
    end)

    spec.test("a read-only switch turned on after the commit does not stop the resolve", function(expect)
        runOnTradeStage(31, function(stage)
            local readOnly = false
            local a = stage.node("A", {
                moveBlocked = function(_: PlayerDataTypes.Session, _: string?): PlayerDataTypes.Reason?
                    return if readOnly then "Closed" else nil
                end,
            })
            local item = start(stage, a)
            -- The switch blocks every move of value at the instant the commit is in its key.
            atWrite(stage, "A", DECISIONS, 1, function()
                readOnly = true
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(4)
            expect.equal(trade.pending.result(), { ok = true }, "that move was decided at the prepare")
            expect.equal({ balance(a, BUYER), balance(a, SELLER) }, { 70, 30 })
            expect.equal(a.base.core.apply(BUYER, "Coins.giveGift", { id = "g", amount = 1 }).reason, "Closed")
        end)
    end)

    spec.test("a record whose saves fail cannot move value: a trade is refused at once", function(expect)
        runOnTradeStage(26, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "A", store = PLAYERS, key = "u1002" })
            stage.sleep(12)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            expect.equal(trade.pending.result(), { ok = false, reason = "NotConfirmed", detail = "player/u1002" })
        end)
    end)

    spec.test("a lease that closed while the prepares ran aborts the trade", function(expect)
        runOnTradeStage(27, function(stage)
            local a = stage.node("A", { abortSeconds = 300 })
            local item = start(stage, a)
            -- The prepare of the buyer is slow, and meanwhile the saves of the seller fail: its
            -- lease is no longer open when the coordinator comes to decide.
            stage.world.faults.add({
                kind = "delay",
                op = "UpdateAsync",
                server = "A",
                store = PLAYERS,
                key = "u1002",
                seconds = 14,
                count = 1,
            })
            atWrite(stage, "A", PLAYERS, 1, function()
                local mend = stage.world.faults.add({
                    kind = "error",
                    op = "UpdateAsync",
                    server = "A",
                    store = PLAYERS,
                    key = "u1001",
                })
                atWrite(stage, "A", PLAYERS, 1, mend)
            end)
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(20)
            expect.equal(trade.pending.result(), { ok = false, reason = "Aborted", detail = "NotConfirmed" })
            expect.equal(holds(a, SELLER, item), true)
        end)
    end)

    spec.test("a call to the decision store that raises is made again", function(expect)
        runOnTradeStage(28, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            stage.world.faults.add({ kind = "error", op = "UpdateAsync", server = "A", store = DECISIONS, count = 2 })
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(6)
            expect.equal(trade.pending.status(), "done")
            expect.equal(a.base.core.counters["transactions.decisionUnreachable"], nil)
        end)
    end)

    spec.test("the zone is merged from what the key holds, not from what memory believes", function(expect)
        runOnTradeStage(29, function(stage)
            local a = stage.node("A")
            local merge = a.plugin and a.plugin.merge
            assert(merge ~= nil, "no plug-in")
            local session: PlayerDataTypes.Session = { id = 1, sessionId = "job#1", record = "player/u1" }
            local save: PlayerDataTypes.SaveContext =
                { session = session, revision = 1, releases = false, memory = {}, written = false }
            local prepare = { id = "t1", participants = {}, steps = {}, slices = {}, by = "job", at = 1 }
            local inKey = { resolved = { t1 = { outcome = "applied", n = 1 } }, count = 1 }
            local memory = { resolved = {}, count = 0, prepare = prepare }
            expect.equal(merge("tx", inKey, memory, save), inKey, "the prepare is refused")
        end)
    end)
end
