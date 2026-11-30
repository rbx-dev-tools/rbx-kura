local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "shutdownFiftyPlayers",
    summary = "A server with fifty players shuts down while every data store call takes one to "
        .. "three seconds; eight players had just left, so their releases are still in flight.",
    proves = { "E4" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 50)
        stage.sleep(stage.random.range(120, 500))
        stage.world.faults.latency.min, stage.world.faults.latency.max = 1, 3
        for userId = 1001, 1008 do
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 0.1))
        end
        stage.platform.gameOf("A").shutdown()
        stage.sleep(30)
    end,
}

return scenario
