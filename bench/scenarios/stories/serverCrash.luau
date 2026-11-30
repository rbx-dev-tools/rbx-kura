local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "serverCrash",
    summary = "A server crashes mid-play; its players come back on another server.",
    proves = { "E3", "P4" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(60, 900))
        a.crash()
        for userId = 1001, 1004 do
            stage.platform.leave(userId, true)
            stage.platform.join(userId, "B")
        end
        stage.sleep(900)
    end,
}

return scenario
