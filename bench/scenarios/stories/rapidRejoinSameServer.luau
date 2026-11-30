local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "rapidRejoinSameServer",
    summary = "A player leaves and rejoins the same server within two seconds, five times over.",
    proves = { "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 3)
        for _ = 1, 5 do
            stage.sleep(stage.random.range(10, 120))
            stage.platform.leave(1001)
            stage.sleep(stage.random.range(0, 2))
            stage.platform.join(1001, "A")
        end
        stage.sleep(120)
    end,
}

return scenario
