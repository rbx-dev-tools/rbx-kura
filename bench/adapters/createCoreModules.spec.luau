-- With the modules that move value, the core breaches nothing by design: the test game moves no
-- trade and no dropped item by hand on this adapter. The seeds below are runs where the game did
-- (a trade as four changes in memory, a dropped item held by the memory of the server) and a
-- crash, a freeze or a lost lease left one side durable without the other: T1 and I1 on every one
-- of them before the trades went through the transactions module and the drops through the drops
-- module.
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("./adapterFactories")
local checkHistory = require("../invariants/checkHistory")
local runScenario = require("../scenarios/runScenario")
local scenarioNamed = require("../scenarios/scenarioNamed")

-- The requirements breached by one seed of one scenario on the core in the session mode.
local function breached(name: string, seed: number): { string }
    local scenario = scenarioNamed(name)
    if scenario == nil then
        error(`no scenario named {name}`)
    end
    local ids: { string } = {}
    for _, violation in checkHistory(runScenario(scenario, adapterFactories.playerdata(), seed)).violations do
        table.insert(ids, `{violation.id}: {violation.rule}; {violation.detail}`)
    end
    return ids
end

return function(spec: SpecTypes.Spec)
    spec.test("the adapter offers the trades and the dropped items of the modules", function(expect)
        local capabilities = adapterFactories.playerdata().capabilities
        expect.truthy(capabilities.transactions, "transactions")
        expect.truthy(capabilities.drops, "drops")
        -- The unlocked mode refuses every module that moves value (C3).
        local unlocked = adapterFactories["playerdata-unlocked"]().capabilities
        expect.equal(unlocked.transactions, nil, "no transactions unlocked")
        expect.equal(unlocked.drops, nil, "no drops unlocked")
    end)

    spec.test("a crash after a trade leaves it whole or absent (serverCrash 24, once T1)", function(expect)
        expect.equal(breached("serverCrash", 24), {})
    end)

    spec.test("a frozen server's trade is whole or absent (frozenServerBuffered 2, once T1)", function(expect)
        expect.equal(breached("frozenServerBuffered", 2), {})
    end)

    spec.test(
        "a receipt that cannot be granted leaves trades whole (receiptGrantImpossible 19, once T1)",
        function(expect)
            expect.equal(breached("receiptGrantImpossible", 19), {})
        end
    )

    spec.test("a dropped item ends in one record when a server freezes (frozenServer 23, once I1)", function(expect)
        expect.equal(breached("frozenServer", 23), {})
    end)
end
