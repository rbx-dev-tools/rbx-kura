local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "rejoinOldPlayerReferenced",
    summary = "A player rejoins the same server before it handled the departure of the previous "
        .. "Player object, which is still referenced: two visits of one user overlap.",
    proves = { "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 3)
        for _ = 1, 4 do
            stage.sleep(stage.random.range(10, 120))
            stage.platform.leave(1001, true)
            stage.sleep(stage.random.range(0, 1))
            stage.platform.join(1001, "A")
            stage.sleep(stage.random.range(0.2, 5))
            stage.platform.notice(1001, "A")
        end
        stage.sleep(120)
    end,
}

return scenario
