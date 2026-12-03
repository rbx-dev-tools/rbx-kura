-- The rest pass on the core (`restPass`): a server crashes in the middle of a trade and nobody
-- comes back during the story, so records are left prepared at rest. The pass, every player back
-- once and then the sweep, must leave none prepared and no decision key; without it (the same
-- adapter with no sweep), T6 is breached on the same runs.
local AdapterTypes = require("../adapters/AdapterTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local GameTypes = require("../game/GameTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SimFormat = require("../sim/SimFormat")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("../invariants/checkHistory")
local countViolations = require("../spec/countViolations")
local createBuild = require("../game/createBuild")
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
-- A build with a migration starts on one server, which then shuts down: the deployment was rolled
-- back, and no tool rolled the build out.
local rolledBack: ScenarioTypes.Scenario = {
    name = "rolledBack",
    summary = "A build with a migration runs on one server, which shuts down: a rolled back deployment.",
    proves = { "T6" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 2)
        stage.server("B", nil, createBuild({ name = "new", migrations = { "stamp" } }))
        stage.platform.leave(1001)
        stage.platform.join(1001, "B")
        stage.sleep(20)
        stage.platform.gameOf("B").shutdown()
        stage.sleep(5)
    end,
}

return function(spec: SpecTypes.Spec)
    spec.test("the rest pass resolves the records a crash left prepared, and clears the keys", function(expect)
        local adapter = adapterFactories.kura()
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

    spec.test(
        "a key the deployed build cannot sweep after a rollback is swept in the build of the pass",
        function(expect)
            local adapter = adapterFactories.kura()
            local sweep = adapter.tools.sweep
            assert(sweep ~= nil, "the core has a sweep")
            local seen: { booted: GameTypes.Build?, declared: { { string } } } = { declared = {} }
            local watched: AdapterTypes.Adapter = table.clone(adapter)
            watched.boot = function(server, options)
                if server.name == SimFormat.REST_OWNER then
                    seen.booted = options.build
                end
                return adapter.boot(server, options)
            end
            watched.tools = table.clone(adapter.tools)
            watched.tools.sweep = function(server, ids, build)
                table.insert(seen.declared, build.migrations)
                local swept = sweep(server, ids, build)
                -- What the core answers when the records hold a migration the declared build lacks:
                -- refused with `NewerData`, the key left.
                return swept and #build.migrations > 0
            end
            checkHistory(runScenario(rolledBack, watched, 1))
            local booted = seen.booted
            expect.equal(
                if booted ~= nil then booted.migrations else nil,
                { "stamp" },
                "the players came back to the newest build"
            )
            expect.equal(seen.declared, { {}, { "stamp" } }, "the deployed build first, then the build of the pass")
        end
    )
end
