-- How long a transaction reserves its slices, and what that costs the `beforeSave` collectors of a
-- player who leaves: the save that releases is their last call.
local KuraTypes = require("../../src/KuraTypes")
local ModuleBenchTypes = require("../../bench/modules/ModuleBenchTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransactionTypes = require("./TransactionTypes")
local createTransactionBench = require("../../bench/modules/createTransactionBench")
local reserves = require("./reserves")

type Coins = { balance: number }

local PAYER, PAYEE = 1001, 1002
local PAYEE_KEY, PAYER_KEY = "u1002", "u1001"

local SESSION: KuraTypes.Session = { id = PAYER, sessionId = "a#1", record = "player/u1001" }

local function holdIn(
    member: TransactionTypes.Member,
    phase: TransactionTypes.Phase,
    decision: TransactionTypes.DecisionState?
): TransactionTypes.Hold
    local prepared: TransactionTypes.Prepared = {
        id = "t1",
        participants = { SESSION.record },
        steps = { { operation = "Coins.spend", args = 5 } },
        slices = { "coins" },
        by = "a",
        at = 1,
    }
    return {
        member = member,
        name = SESSION.record,
        session = SESSION,
        prepared = prepared,
        phase = phase,
        decision = decision,
    }
end

type Leaving = {
    bench: ModuleBenchTypes.TransactionBench,
    payer: KuraTypes.Session,
    -- How many times the collector of the payer's coins was called.
    collected: () -> number,
    -- Makes the next call to the decision store take `seconds` (two when nil), or run `before`
    -- first.
    slowDecision: (seconds: number?) -> (),
    atDecision: (before: () -> ()) -> (),
    -- Starts the release of the payer in its own thread; nil while it is under way.
    leave: () -> () -> KuraTypes.SaveOutcome?,
}

-- A payer with 50 coins and a payee with none, and a fast counter that holds 7 more coins of the
-- payer for its next save, as a game keeps a value that changes too often to write each time.
local function leaving(): Leaving
    local bench = createTransactionBench()
    local held, calls = 0, 0
    bench.coins.beforeSave(function(id: KuraTypes.Id, data: Coins): Coins?
        if id ~= PAYER then
            return nil
        end
        calls += 1
        local flushed = held
        held = 0
        return { balance = data.balance + flushed }
    end)
    local payer = bench.load(PAYER)
    bench.load(PAYEE)
    bench.host.apply(payer, "Coins.earn", 50, nil, "game")
    bench.store.saveAsync(PAYER)
    held, calls = 7, 0
    bench.store.signals.released.connect(function(id: KuraTypes.Id)
        if id == PAYER then
            -- What the counter still held leaves with the player.
            held = 0
        end
    end)
    local update = bench.decisions.update
    local function once(before: () -> ())
        bench.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
            bench.decisions.update = update
            before()
            update(id, transform)
        end
    end
    return {
        bench = bench,
        payer = payer,
        collected = function(): number
            return calls
        end,
        slowDecision = function(seconds: number?)
            once(function()
                bench.host.services.tasks.wait(seconds or 2)
            end)
        end,
        atDecision = once,
        leave = function(): () -> KuraTypes.SaveOutcome?
            local answer: { outcome: KuraTypes.SaveOutcome? } = {}
            bench.host.services.tasks.spawn(function()
                answer.outcome = bench.store.releaseAsync(payer)
            end)
            return function(): KuraTypes.SaveOutcome?
                return answer.outcome
            end
        end,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a hold reserves its slices until its steps are in memory or it is aborted", function(expect)
        local member = createTransactionBench().state.members[1]
        expect.equal(reserves(nil, "coins"), false, "no hold")
        -- The phase comes in as a typed argument: one solver widens the items of a list to strings.
        local function reserving(phase: TransactionTypes.Phase, label: string)
            expect.equal(reserves(holdIn(member, phase, nil), "coins"), true, label)
            expect.equal(reserves(holdIn(member, phase, "committed"), "coins"), true, `{label}, committed`)
            expect.equal(
                reserves(holdIn(member, phase, "aborted"), "coins"),
                false,
                `{label}, aborted: nothing will apply`
            )
            expect.equal(reserves(holdIn(member, phase, nil), "bag"), false, "the other slices keep working")
            expect.equal(reserves(holdIn(member, phase, nil), nil), true, "the record has a reservation")
        end
        reserving("reserved", "reserved")
        reserving("prepared", "prepared")
        reserving("decided", "decided")
        reserving("applying", "applying")
        local function free(phase: TransactionTypes.Phase, label: string)
            local hold = holdIn(member, phase, "committed")
            expect.equal(reserves(hold, "coins"), false, `{label}: nothing is left to apply`)
            expect.equal(reserves(hold, nil), false, label)
        end
        free("asked", "asked")
        free("resolved", "resolved")
    end)

    spec.test(
        "a collector's value reaches the release save of a player who leaves right after a trade",
        function(expect)
            local made = leaving()
            local bench = made.bench
            -- The trade commits, and the write that would record it in the payer's key fails.
            made.atDecision(function()
                bench.world.failNext("UpdateAsync", PAYER_KEY, "before")
            end)
            local trade = bench.transactions.transact({ bench.spend(PAYER, 20), bench.earn(PAYEE, 20) })
            expect.equal(trade.result(), { ok = false, reason = "Unresolved" })
            expect.equal(bench.balance(PAYEE), 20, "both sides follow in memory")
            local hold = bench.state.holds[made.payer.sessionId]
            expect.equal(hold and hold.phase, "asked", "the steps are in memory and no saved write resolved them")
            expect.equal(bench.transactions.busy(PAYER, "coins"), false, "so nothing is reserved any more")

            -- The player leaves before the next save: the release is the last call of the collector.
            expect.equal(made.collected(), 1, "the save that failed called it: the slice was free already")
            expect.equal(made.leave()(), "Saved")
            expect.equal(made.collected(), 2)
            expect.equal(bench.world.counts["release.heldForReserved"], nil, "the release did not wait")
            bench.load(PAYER)
            expect.equal(bench.balance(PAYER), 37, "50, less the 20 of the trade, plus the 7 the counter held")
            expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER, PAYEE }), "applied")
        end
    )

    spec.test("a participant that leaves before the decision is collected and released with the abort", function(expect)
        local made = leaving()
        local bench = made.bench
        -- The prepare of the payee fails, so the coordinator asks for the abort, which is slow.
        bench.world.failNext("UpdateAsync", PAYEE_KEY, "before")
        made.slowDecision()
        local trade = bench.transactions.transact({ bench.spend(PAYER, 20), bench.earn(PAYEE, 20) })
        expect.equal(trade.status(), "pending")
        expect.equal(bench.transactions.busy(PAYER, "coins"), true)
        local left = made.leave()
        bench.world.advance(1)
        expect.equal(left(), nil, "the release waits for the reserved slice")
        bench.world.advance(1.2)
        expect.equal(left(), "Saved", "the abort freed the slice, well before the wait ran out")
        expect.equal(made.collected(), 1)
        expect.equal(bench.world.counts["release.heldForReserved"], 1)
        bench.world.advance(10)
        expect.equal(trade.result(), { ok = false, reason = "Unresolved" }, "the release landed after the report")
        bench.load(PAYER)
        expect.equal(bench.world.counts["transactions.loadResolved"], nil, "the release wrote the abort it waited for")
        expect.equal(bench.balance(PAYER), 57, "nothing of the trade, and the 7 the counter held")
        expect.equal(bench.balance(PAYEE), 0)
        expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER, PAYEE }), "aborted")
    end)

    spec.test("a participant that leaves while the commit is on its way is released with the trade", function(expect)
        local made = leaving()
        local bench = made.bench
        made.slowDecision()
        local trade = bench.transactions.transact({ bench.spend(PAYER, 20), bench.earn(PAYEE, 20) })
        local left = made.leave()
        bench.world.advance(2.5)
        -- Committed, and the payer is releasing: its release waited for the decision, so the
        -- steps enter its memory, the slice is free, and the release collects and carries both.
        expect.equal(bench.balance(PAYEE), 20)
        expect.equal(left(), "Saved", "the commit freed the slice, well before the wait ran out")
        expect.equal(made.collected(), 1, "the collector runs once the steps are in memory")
        bench.world.advance(10)
        bench.load(PAYER)
        expect.equal(bench.world.counts["transactions.loadResolved"], nil, "the release wrote the commit")
        expect.equal(bench.balance(PAYER), 37, "50, less the 20 of the trade, plus the 7 the counter held")
        expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER, PAYEE }), "applied")
        expect.equal(bench.world.counts["transactions.stuck"], nil)
    end)

    spec.test("a decision slower than a few seconds still reaches the release of a participant", function(expect)
        -- A slow data store: the abort lands 7 s after the payer began to release, as the abort of a
        -- trade prepared just before a shutdown did, 5.5 s after (bench, `restartAnnouncedSlowStore`
        -- seed 5 at 20 s). The release waits up to one renewal period, so its write carries the abort.
        local made = leaving()
        local bench = made.bench
        bench.world.failNext("UpdateAsync", PAYEE_KEY, "before")
        made.slowDecision(7)
        local trade = bench.transactions.transact({ bench.spend(PAYER, 20), bench.earn(PAYEE, 20) })
        local left = made.leave()
        bench.world.advance(6.8)
        expect.equal(left(), nil, "the release still waits for the decision")
        bench.world.advance(0.4)
        expect.equal(left(), "Saved")
        expect.equal(made.collected(), 1, "the collector ran once, for the release, after the abort")
        bench.world.advance(10)
        bench.load(PAYER)
        expect.equal(bench.world.counts["transactions.loadResolved"], nil, "the release wrote the abort")
        expect.equal(bench.balance(PAYER), 57, "nothing of the trade, and the 7 the counter held")
        expect.equal(bench.transactions.outcomeAsync(trade.id, { PAYER, PAYEE }), "aborted")
    end)
end
