local SpecTypes = require("../../../bench/spec/SpecTypes")
local StandinFormat = require("../../../bench/standin/StandinFormat")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local TransactionFormat = require("./TransactionFormat")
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
    spec.test("a closed switch refuses a trade at once, and one closed before the decision aborts it", function(expect)
        runOnTradeStage(21, function(stage)
            local closed: string? = "Closed"
            local asked: { string } = {}
            local a = stage.node("A", {
                allow = function(_, channel: string): string?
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
                closing = function(): boolean
                    return closing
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
            local plugin = a.plugin
            assert(plugin ~= nil, "no plug-in")
            local function closeTime(): number
                local taken: number? = nil
                local before = stage.world.scheduler.now()
                a.server.spawn(function()
                    plugin.beforeClose()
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
                transactions.step(BUYER, { name = "Coins.giveGift" }, { id = "burn", amount = 5 }),
            })
            stage.sleep(3)
            expect.equal(alone.status(), "done", "one record is within the limit")
            expect.equal(balance(a, BUYER), 95)
        end)
    end)

    spec.test("a committed step the game no longer accepts stays stored, reserved and counted", function(expect)
        runOnTradeStage(25, function(stage)
            local a = stage.node("A")
            local item = start(stage, a)
            local standin = a.base.standin
            -- The decision is held on its way, and meanwhile the game marks the sword as dropped:
            -- no value leaves, so the reservation does not stop it, and `Bag.give` then refuses.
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
            expect.equal(standin.apply(SELLER, "Bag.drop", { id = item }).ok, true)
            stage.sleep(4)
            expect.equal(trade.pending.result(), { ok = false, reason = "Unresolved" })
            expect.equal(standin.counters["transactions.stuck"], 1)
            expect.equal(#standin.warnings, 1)
            expect.equal(balance(a, BUYER), 70, "the other side is applied")
            expect.equal(balance(a, SELLER), 0, "nothing is applied in part")
            local _, _, sellerZone = stored(stage.world, SELLER, item)
            expect.truthy(sellerZone.pending, "the future state stays in the key")
            local decided = decision(stage.world, trade.pending.id)
            assert(decided ~= nil, "the key was removed")
            expect.equal(decided.state, "committed")
            expect.equal(decided.acknowledged, { ["player/u1002"] = true })
            local transactions = a.transactions
            assert(transactions ~= nil, "no module")
            expect.equal(transactions.busy(SELLER, "bag"), true)

            -- Once the game puts the sword back, the next saved write of the seller applies it.
            expect.equal(standin.apply(SELLER, "Bag.restore", { id = item }).ok, true)
            stage.sleep(25)
            expect.equal(balance(a, SELLER), 30)
            expect.equal(holds(a, SELLER, item), false)
            expect.equal(transactions.busy(SELLER, "bag"), false)
            expect.equal(decision(stage.world, trade.pending.id), nil)
            expect.equal(standin.counters["transactions.conflict"], nil)
        end)
    end)
end
