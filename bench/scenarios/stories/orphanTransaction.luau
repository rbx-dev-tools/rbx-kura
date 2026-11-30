local DataStoreTypes = require("../../fakes/DataStoreTypes")
local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "orphanTransaction",
    summary = "A server crashes in the middle of a trade; one of the two players comes back, the other "
        .. "never does, and a day later the sweep runs: no record may stay prepared.",
    proves = { "T6", "T2" },
    needs = { "transactions", "sweep" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(stage.random.range(20, 120))
        stage.act("A", 1002, "mint")
        stage.act("A", 1001, "earn")
        stage.sleep(0.1)
        -- The server crashes at the first or the second profile write of the trade.
        local step, seen = stage.random.integer(1, 2), 0
        local stop = stage.world.watchCommits(function(commit: DataStoreTypes.Commit)
            if commit.writer == "A" and commit.store == stage.adapter.store then
                seen += 1
                if seen == step then
                    a.crash()
                end
            end
        end)
        stage.act("A", 1001, "trade", { other = 1002 })
        stage.sleep(5)
        stop()
        a.crash()
        stage.platform.leave(1001, true)
        stage.platform.leave(1002, true)
        stage.platform.join(1001, "B")
        stage.sleep(120)
        stage.platform.leave(1001)
        -- The sweep only looks at what has been hanging for a day.
        stage.sleep(86400 + 600)
        stage.tools.sweep()
        stage.sleep(120)
    end,
}

return scenario
