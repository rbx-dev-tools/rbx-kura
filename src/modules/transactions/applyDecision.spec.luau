-- The steps of a committed transaction, applied as decided: a host that throws does not end the
-- reservation, and a read-only mode does not stop a load.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local atWrite = require("../../../bench/transactions/atWrite")
local balance = require("../../../bench/transactions/heldCoins")
local createTransactionBench = require("./createTransactionBench")
local holds = require("../../../bench/transactions/heldItem")
local runOnTradeStage = require("../../../bench/transactions/runOnTradeStage")
local start = require("../../../bench/transactions/startPair")

local DECISIONS = TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002

return function(spec: SpecTypes.Spec)
    spec.test("steps that throw leave the transaction stored and its slices reserved", function(expect)
        local throwing = true
        local bench = createTransactionBench(function(host: PlayerDataTypes.Host)
            local steps = host.steps
            host.steps = function(
                session: PlayerDataTypes.Session,
                named: { PlayerDataTypes.NamedStep },
                mode: PlayerDataTypes.StepsMode,
                counterpart: string?
            ): PlayerDataTypes.Tried
                -- A rolling update: this build no longer runs a step another one stored.
                if mode == "decided" and throwing then
                    error("boom", 0)
                end
                return steps(session, named, mode, counterpart)
            end
        end)
        local payer, payee = bench.load(SELLER), bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil)
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(trade.result(), { ok = false, reason = "Unresolved" })
        expect.equal(#bench.world.failures, 0, "the coordinator did not die of it")
        expect.equal(bench.world.counts["transactions.stuck"], 2)
        for _, session in { payer, payee } do
            local hold = bench.state.holds[session.sessionId]
            expect.equal(hold and hold.phase, "decided", "no hold is left applying")
        end
        expect.equal(bench.transactions.busy(SELLER, "coins"), true)
        expect.equal(bench.host.apply(payer, "Coins.earn", 1, nil).reason, "Busy", "the reservation is still on")
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 50, 0 })
        expect.equal(bench.state.active, 0)
        -- A saved write tries the steps again, and they throw again.
        bench.playerData.saveAsync(SELLER)
        expect.equal(bench.transactions.busy(SELLER, "coins"), true)

        -- Once the build runs the steps again, the next saved write of each record applies them.
        throwing = false
        bench.playerData.saveAsync(SELLER)
        bench.playerData.saveAsync(BUYER)
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 30, 20 })
        expect.equal(bench.transactions.busy(SELLER, "coins"), false)
        expect.equal(bench.transactions.outcome(trade.id, { SELLER, BUYER }), "applied")
        expect.equal(bench.keys[trade.id], nil, "the decision key is gone")
        expect.equal(bench.world.counts["transactions.stuck"], 2, "a refusal is counted once")
    end)

    spec.test("a server in read-only mode still loads a record whose transaction committed", function(expect)
        runOnTradeStage(32, function(stage)
            local a = stage.node("A")
            local c = stage.node("C", {
                exitBlocked = function(_: PlayerDataTypes.Session, _: string?): string?
                    return "Closed"
                end,
            })
            local item = start(stage, a)
            -- The coordinator dies with its commit in the key and nothing resolved.
            atWrite(stage, "A", DECISIONS, 1, function()
                a.server.crash()
            end)
            stage.trade(a, SELLER, BUYER, item, 30)
            stage.sleep(2)
            stage.join(c, SELLER)
            expect.equal(stage.joined(c, SELLER, 80), true, "the seller is not locked out")
            expect.equal(holds(c, SELLER, item), false)
            expect.equal(balance(c, SELLER), 30)
            expect.equal(c.base.core.counters["transactions.stuck"], nil)
            expect.equal(c.base.core.apply(SELLER, "Coins.giveGift", { id = "g", amount = 1 }).reason, "Closed")
        end)
    end)
end
