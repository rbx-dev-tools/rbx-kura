-- What a coordinator does with a decision key that holds something it may not adopt: it writes
-- nothing over it, settles `unresolved` and keeps its records reserved, as for a store it cannot
-- reach.
local SpecTypes = require("../../bench/spec/SpecTypes")
local createTransactionBench = require("../../bench/modules/createTransactionBench")

local SELLER, BUYER = 1001, 1002

return function(spec: SpecTypes.Spec)
    spec.test("a coordinator never writes over a decision key this build cannot read", function(expect)
        local bench = createTransactionBench()
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        -- Another transaction of a later build got the same id first, in a format this one does
        -- not know.
        local later = { format = 2, decision = { state = "aborted" } }
        local update = bench.decisions.update
        bench.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
            bench.decisions.update = update
            bench.keys[id] = later
            update(id, transform)
        end
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(trade.result(), { ok = false, reason = "Unresolved" })
        expect.equal(bench.keys[trade.id], later, "the key holds what it held")
        expect.equal(bench.world.counts["transactions.decisionUnreadable"], 1)
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 50, 0 }, "nothing applied")
        expect.equal(bench.transactions.busy(SELLER, "coins"), true, "the records stay reserved")
    end)

    spec.test("a coordinator never adopts the decision of other participants under its id", function(expect)
        local bench = createTransactionBench()
        local payer = bench.load(SELLER)
        bench.load(BUYER)
        bench.host.apply(payer, "Coins.earn", 50, nil, "game")
        -- Another transaction got the same id first, from services that repeat a job id.
        local theirs = {
            state = "aborted",
            participants = { "player/u7", "player/u8" },
            acknowledged = {},
            by = "other",
            at = 1,
        }
        local update = bench.decisions.update
        bench.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
            bench.decisions.update = update
            bench.keys[id] = theirs
            update(id, transform)
        end
        local trade = bench.transactions.transact({ bench.spend(SELLER, 20), bench.earn(BUYER, 20) })
        expect.equal(trade.result(), { ok = false, reason = "Unresolved" }, "not the outcome of the other")
        expect.equal(bench.keys[trade.id], theirs, "the key holds what it held")
        expect.equal(bench.world.counts["transactions.decisionMismatched"], 1)
        local warning = bench.world.warnings[#bench.world.warnings]
        expect.truthy(string.find(warning, "an id used twice", 1, true), "reported as a collision")
        expect.equal({ bench.balance(SELLER), bench.balance(BUYER) }, { 50, 0 }, "nothing applied")
        expect.equal(bench.transactions.busy(SELLER, "coins"), true, "the records stay reserved")
    end)
end
