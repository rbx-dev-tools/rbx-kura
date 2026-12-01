-- The rest pass on the core (`restPass`): a server crashes in the middle of a trade and nobody
-- comes back during the story, so records are left prepared at rest. The pass, every player back
-- once and then the sweep, must leave none prepared and no decision key; without it (the same
-- adapter with no sweep), T6 is breached on the same runs.
local AdapterTypes = require("../adapters/AdapterTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("../invariants/checkHistory")
local countViolations = require("../spec/countViolations")
local joinMany = require("./joinMany")
local runScenario = require("./runScenario")

local crashInTrade: ScenarioTypes.Scenario = {
    name = "crashInTrade",
    summary = "A server crashes at the first profile write of a trade, and nobody comes back.",
    proves = { "T6" },
    needs = { "transactions" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(30)
        stage.act("A", 1002, "mint")
        stage.act("A", 1001, "earn")
        stage.sleep(0.1)
        local stop = stage.world.watchCommits(function(commit: DataStoreTypes.Commit)
            if commit.writer == "A" and commit.store == stage.adapter.store then
                a.crash()
            end
        end)
        stage.act("A", 1001, "trade", { other = 1002 })
        stage.sleep(5)
        stop()
        a.crash()
        stage.platform.leave(1001, true)
        stage.platform.leave(1002, true)
    end,
}

return function(spec: SpecTypes.Spec)
    spec.test("the rest pass resolves the records a crash left prepared, and clears the keys", function(expect)
        local adapter = adapterFactories.playerdata()
        local unswept: AdapterTypes.Adapter = table.clone(adapter)
        unswept.capabilities = table.clone(adapter.capabilities)
        unswept.capabilities.sweep = false
        local prepared = 0
        for seed = 1, 5 do
            local swept = checkHistory(runScenario(crashInTrade, adapter, seed))
            local left = checkHistory(runScenario(crashInTrade, unswept, seed))
            if swept.metrics.preparedAtRest > 0 then
                prepared += 1
                expect.equal(countViolations(swept, "T6"), 0, `T6 after the pass, seed {seed}`)
                expect.truthy(countViolations(left, "T6") > 0, `T6 without the pass, seed {seed}`)
            end
            expect.equal(left.metrics.preparedAtRest, swept.metrics.preparedAtRest, `same run, seed {seed}`)
        end
        -- The story must leave something to resolve, or the test proves nothing.
        expect.truthy(prepared > 0, "no seed left a record prepared at rest")
    end)
end
