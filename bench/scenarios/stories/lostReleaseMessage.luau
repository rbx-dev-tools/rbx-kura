local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "lostReleaseMessage",
    summary = "The same departure, but every message between servers is lost: the old server only "
        .. "learns from the key.",
    proves = { "P2", "P3", "P4" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        stage.world.messaging.setLossChance(1)
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(30, 600))
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(60, 900))
        stage.platform.notice(1001, "A")
        stage.sleep(400)
    end,
}

return scenario
