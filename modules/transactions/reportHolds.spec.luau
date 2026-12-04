-- The problems of a trade come once per record it concerns (requirement X8), each with the store
-- and the key of its own record and the id of the trade, on the signal of the instance that
-- holds it: a committed trade that cannot be applied, and a trade whose decision cannot be had.
local Kura = require("./roblox_packages/Kura")
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createTransactionBench = require("../../bench/modules/createTransactionBench")

local SELLER, BUYER = 1001, 1002

-- The problems of one kind the store reported, as "<store>/<key> <transaction>", sorted.
local function told(problems: { KuraTypes.Problem }, kind: KuraTypes.ProblemKind): { string }
    local lines: { string } = {}
    for _, problem in problems do
        if problem.kind == kind then
            table.insert(lines, `{problem.store}/{problem.key or "?"} {problem.transaction or "?"}`)
        end
    end
    table.sort(lines)
    return lines
end

local function watch(store: KuraTypes.Store): { KuraTypes.Problem }
    local problems: { KuraTypes.Problem } = {}
    store.signals.problem.connect(function(problem)
        table.insert(problems, problem)
    end)
    return problems
end

return function(spec: SpecTypes.Spec)
    spec.test("a committed trade stuck on both records is one TradeStuck per record", function(expect)
        local bench = createTransactionBench()
        local broken = false
        Kura.internal.hostOf(bench.store).register({
            name = "spec-broken",
            zones = {},
            changeBlocked = function(_: KuraTypes.Session, _: string): KuraTypes.BlockReason?
                if broken then
                    error("boom", 0)
                end
                return nil
            end,
        })
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        local problems = watch(bench.store)
        -- The plug-in starts to throw once the commit is decided: neither side can apply it.
        local update = bench.decisions.update
        bench.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
            bench.decisions.update = update
            broken = true
            update(id, transform)
        end
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(trade.result(), { ok = false, reason = "Unresolved" })
        local seller, buyer = bench.store.nameOf(SELLER), bench.store.nameOf(BUYER)
        local expected = {
            `{seller.store}/{seller.key} {trade.id}`,
            `{buyer.store}/{buyer.key} {trade.id}`,
        }
        table.sort(expected)
        expect.equal(told(problems, "TradeStuck"), expected, "one per record, each with its key")
        expect.equal(told(problems, "TradeUnresolved"), expected, "neither record could confirm the outcome")
        for _, problem in problems do
            expect.equal(problem.id == SELLER or problem.id == BUYER, true)
            expect.equal(problem.server, "a")
        end
    end)

    spec.test("a decision store that cannot be reached is one TradeUnresolved per record", function(expect)
        local bench = createTransactionBench()
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        local problems = watch(bench.store)
        bench.decisions.update = function(_: string, _: (stored: unknown) -> unknown): ()
            error("502: API Services rejected request with error", 0)
        end
        local trade: Kura.Pending<nil>? = nil
        bench.world.server("a").tasks.spawn(function()
            trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        end)
        bench.world.advance(30)
        assert(trade ~= nil, "no trade")
        expect.equal(trade.status(), "unresolved")
        local seller, buyer = bench.store.nameOf(SELLER), bench.store.nameOf(BUYER)
        local expected = {
            `{seller.store}/{seller.key} {trade.id}`,
            `{buyer.store}/{buyer.key} {trade.id}`,
        }
        table.sort(expected)
        expect.equal(told(problems, "TradeUnresolved"), expected, "once per record, not once per retry")
        local lines = 0
        for _, warning in bench.world.warnings do
            if string.find(warning, "TradeUnresolved ", 1, true) == 1 then
                lines += 1
            end
        end
        expect.equal(lines, 2, "one line each")
    end)
end
