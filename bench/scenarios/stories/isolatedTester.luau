local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "isolatedTester",
    summary = "A player is made an isolated tester by configuration, plays, and is put back: the tester "
        .. "starts from a fresh profile and the production profile is not touched meanwhile.",
    proves = { "N4" },
    needs = { "naming" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(60, 200))
        stage.platform.leave(1001)
        stage.sleep(5)
        stage.tools.isolate(1001, true)
        stage.platform.join(1001, "A")
        stage.sleep(stage.random.range(60, 200))
        stage.platform.leave(1001)
        stage.sleep(5)
        stage.tools.isolate(1001, false)
        stage.platform.join(1001, "A")
        stage.sleep(120)
    end,
}

return scenario
