local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "unnoticedDeparture",
    summary = "A player joins another server while the old one has not noticed the departure. "
        .. "Messaging works and clocks agree: the control for the next three.",
    proves = { "P2", "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(30, 600))
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(60, 600))
        stage.platform.notice(1001, "A")
        stage.sleep(400)
    end,
}

return scenario
