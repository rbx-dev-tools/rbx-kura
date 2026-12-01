-- The steps of a committed transaction, applied as decided: a host that throws does not end the
-- reservation, and a read-only mode does not stop a load.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local atWrite = require("../../../bench/transactions/atWrite")
local balance = require("../../../bench/transactions/heldCoins")
local createTransactionBench = require("./createTransactionBench")
local holds = require("../../../bench/transactions/heldItem")
local readRecord = require("../../core/record/readRecord")
local readZone = require("./readZone")
local resolveInMemory = require("./resolveInMemory")
local runOnTradeStage = require("../../../bench/transactions/runOnTradeStage")
local start = require("../../../bench/transactions/startPair")

type Coins = { balance: number }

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
                counterpart: string?,
                by: PlayerDataTypes.Plugin?
            ): PlayerDataTypes.Tried
                -- A rolling update: this build no longer runs a step another one stored.
                if mode == "decided" and throwing then
                    error("boom", 0)
                end
                return steps(session, named, mode, counterpart, by)
            end
        end)
        local payer, payee = bench.load(SELLER), bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(trade.result(), { ok = false, reason = "Unresolved" })
        expect.equal(#bench.world.failures, 0, "the coordinator did not die of it")
        expect.equal(bench.world.counts["transactions.stuck"], 2)
        for _, session in { payer, payee } do
            local hold = bench.state.holds[session.sessionId]
            expect.equal(hold and hold.phase, "decided", "no hold is left applying")
        end
        expect.equal(bench.transactions.busy(SELLER, "coins"), true)
        expect.equal(
            bench.host.apply(payer, "Coins.earn", 1, nil, "game").reason,
            "Busy",
            "the reservation is still on"
        )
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

    spec.test("a listener told of a committed step cannot change a reserved slice", function(expect)
        local bench = createTransactionBench()
        local trading = false
        local answers: { string } = {}
        bench.playerData.changed(bench.coins, function(id: PlayerDataTypes.Id, _: Coins, _: Coins, operation: string?)
            if trading and operation ~= nil then
                local bonus = bench.playerData.update(id, bench.coins, function(data: Coins): Coins?
                    return { balance = data.balance + 1000 }
                end)
                table.insert(answers, if bonus.ok then "ok" else bonus.reason)
            end
        end)
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        trading = true
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(trade.result(), { ok = true })
        expect.equal(answers, { "Busy", "Busy" }, "the reservation stands while the steps are applied")
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 30, 20 })
    end)

    spec.test("a save a listener starts inside the steps carries their resolution with them", function(expect)
        local bench = createTransactionBench()
        local name = bench.playerData.nameOf(SELLER)
        local trading = false
        -- What the seller's key held after each save a listener made: the coins of its data,
        -- whether the transaction was still pending, how many outcomes were recorded.
        local keys: { { coins: unknown, pending: boolean, outcomes: number } } = {}
        local resolving: TransactionTypes.Hold? = nil
        bench.playerData.changed(bench.coins, function(id: PlayerDataTypes.Id, _: Coins, _: Coins, _: string?)
            if not trading or id ~= SELLER then
                return
            end
            for _, hold in bench.state.holds do
                if hold.session.id == SELLER then
                    resolving = hold
                end
            end
            -- A game that saves at once what matters to it.
            bench.playerData.saveAsync(id)
            local record = readRecord(bench.world.stored(name.store, name.key))
            assert(record ~= nil, "no record")
            local zone = readZone(record.zones[TransactionFormat.ZONE])
            table.insert(keys, { coins = record.data.coins, pending = zone.pending ~= nil, outcomes = zone.count })
        end)
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        trading = true
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        -- A key with the steps in its data and the transaction still pending would have them
        -- applied a second time by its next owner, if this server stopped there.
        expect.equal(keys, { { coins = { balance = 30 }, pending = false, outcomes = 1 } })
        expect.equal(trade.result(), { ok = true })
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 30, 20 })
        expect.equal(bench.state.holds[payer.sessionId], nil, "that save resolved the hold")
        expect.equal(if resolving ~= nil then resolving.phase else nil, "resolved", "and it stays resolved")
    end)

    spec.test("a hold is not resolved again from inside its own steps", function(expect)
        local bench = createTransactionBench()
        local trading = false
        local answers: { boolean } = {}
        local payer: PlayerDataTypes.Session? = nil
        bench.playerData.changed(bench.coins, function(id: PlayerDataTypes.Id, _: Coins, _: Coins, _: string?)
            local hold = if payer ~= nil then bench.state.holds[payer.sessionId] else nil
            if trading and id == SELLER and hold ~= nil then
                table.insert(answers, resolveInMemory(bench.state, hold, "committed"))
            end
        end)
        local session = bench.load(SELLER)
        payer = session
        bench.load(BUYER)
        bench.host.apply(session, "Coins.earn", 50, nil, "game")
        trading = true
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(answers, { false }, "the steps are not done yet")
        expect.equal(trade.result(), { ok = true })
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 30, 20 }, "applied once")
    end)

    spec.test("a step that throws is reported with the stack of its error", function(expect)
        local bench = createTransactionBench()
        local broken = false
        local function fragile(data: Coins, amount: number): (Coins?, number)
            if broken then
                error("this build cannot run the step", 0)
            end
            return { balance = data.balance + amount }, data.balance + amount
        end
        local receive = bench.playerData.operation({ name = "Coins.receive", slice = bench.coins, run = fragile })
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        -- The step was accepted at the prepare, and throws once the commit is decided.
        local update = bench.decisions.update
        bench.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
            bench.decisions.update = update
            broken = true
            update(id, transform)
        end
        bench.transactions.transact({ bench.spend(SELLER, 20), bench.transactions.step(BUYER, receive, 20) })
        expect.equal(bench.world.counts["transactions.stuck"], 1)
        local warning = bench.world.warnings[#bench.world.warnings]
        local said = string.find(warning, "cannot be applied to player/u1002 (Raised: this build cannot", 1, true)
        expect.truthy(said, "the reason, then the error")
        expect.truthy(string.find(warning, "function fragile", 1, true), "the function that raised is in the report")
    end)

    spec.test(
        "a plug-in whose changeBlocked throws leaves a committed transaction counted and reported",
        function(expect)
            local bench = createTransactionBench()
            local broken = false
            bench.playerData.host.register({
                name = "spec-broken",
                zones = {},
                changeBlocked = function(_: PlayerDataTypes.Session, _: string): PlayerDataTypes.Reason?
                    if broken then
                        error("boom", 0)
                    end
                    return nil
                end,
            })
            local payer = bench.load(SELLER)
            bench.load(BUYER)
            bench.host.apply(payer, "Coins.earn", 50, nil, "game")
            local update = bench.decisions.update
            bench.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
                bench.decisions.update = update
                broken = true
                update(id, transform)
            end
            local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
            expect.equal(trade.result(), { ok = false, reason = "Unresolved" })
            expect.equal(bench.world.counts["transactions.stuck"], 2, "not waited for as a lease that reopens")
            local warning = bench.world.warnings[#bench.world.warnings]
            expect.truthy(string.find(warning, "(PluginFailed)", 1, true), "reported with the reason of its own")
            local failed =
                string.find(bench.world.failures[1], 'changeBlocked of the plug-in "spec-broken" raised: boom', 1, true)
            expect.equal(failed, 1, "the error of the plug-in goes to the report")
            expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 50, 0 }, "nothing is applied in part")
            expect.equal(bench.transactions.busy(SELLER, "coins"), true)

            -- Once the plug-in answers again, the next saved write of each record applies the steps.
            broken = false
            bench.playerData.saveAsync(SELLER)
            bench.playerData.saveAsync(BUYER)
            expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 30, 20 })
            expect.equal(bench.transactions.outcome(trade.id, { SELLER, BUYER }), "applied")
            expect.equal(bench.world.counts["transactions.stuck"], 2, "counted once")
        end
    )

    spec.test("a server in read-only mode still loads a record whose transaction committed", function(expect)
        runOnTradeStage(32, function(stage)
            local a = stage.node("A")
            local c = stage.node("C", {
                exitBlocked = function(_: PlayerDataTypes.Session, _: string?): PlayerDataTypes.Reason?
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
