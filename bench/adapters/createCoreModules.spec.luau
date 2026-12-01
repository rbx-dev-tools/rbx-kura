-- With the modules that move value, the core breaches nothing by design: the test game moves no
-- trade and no dropped item by hand on this adapter. The stories below are the ones where, when the
-- game did (a trade as four changes in memory, a dropped item held by the memory of the server), a
-- crash, a freeze or a lost lease left one side durable without the other: T1 and I1 on every
-- such run before the trades went through the transactions module and the drops through the drops
-- module (serverCrash 24, frozenServerBuffered 2, receiptGrantImpossible 19, frozenServer 23 then).
--
-- A fixed seed stops crossing the crash as soon as anything draws differently on the random
-- streams, so each test takes the first seed of 1 to `SEEDS` whose server stopped with a move not
-- yet written (`movedAcrossStop`), and fails when none does.
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("./adapterFactories")
local checkHistory = require("../invariants/checkHistory")
local movedAcrossStop = require("../spec/movedAcrossStop")
local runScenario = require("../scenarios/runScenario")
local scenarioNamed = require("../scenarios/scenarioNamed")

local SEEDS = 8

-- The T1 and I1 breaches of the first seed of `name` that crosses a stop with a move unwritten,
-- and that seed (nil when none of them does).
local function crossing(name: string): ({ string }, number?)
    local scenario = scenarioNamed(name)
    if scenario == nil then
        error(`no scenario named {name}`)
    end
    local adapter = adapterFactories.playerdata()
    for seed = 1, SEEDS do
        local result = runScenario(scenario, adapter, seed)
        if movedAcrossStop(result.world.history.events, adapter) then
            local ids: { string } = {}
            for _, violation in checkHistory(result).violations do
                if violation.id == "T1" or violation.id == "I1" then
                    table.insert(ids, `{violation.id}: {violation.rule}; {violation.detail}`)
                end
            end
            return ids, seed
        end
    end
    return {}, nil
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

    spec.test("a crash after a trade leaves it whole or absent (once T1)", function(expect)
        local breaches, seed = crossing("serverCrash")
        expect.truthy(seed ~= nil, "no seed crossed a stop with a move unwritten")
        expect.equal(breaches, {})
    end)

    spec.test("a frozen server's trade is whole or absent (once T1)", function(expect)
        local breaches, seed = crossing("frozenServerBuffered")
        expect.truthy(seed ~= nil, "no seed crossed a stop with a move unwritten")
        expect.equal(breaches, {})
    end)

    spec.test("a receipt that cannot be granted leaves trades whole (once T1)", function(expect)
        local breaches, seed = crossing("receiptGrantImpossible")
        expect.truthy(seed ~= nil, "no seed crossed a stop with a move unwritten")
        expect.equal(breaches, {})
    end)

    spec.test("a dropped item ends in one record when a server freezes (once I1)", function(expect)
        local breaches, seed = crossing("frozenServer")
        expect.truthy(seed ~= nil, "no seed crossed a stop with a move unwritten")
        expect.equal(breaches, {})
    end)
end
