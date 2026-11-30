local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "massDepartures",
    summary = "Twenty-six of thirty players leave within seconds and join another server; the four "
        .. "who stay must still be saved on time, and one of them is later taken by another server.",
    proves = { "E3", "P3" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        stage.world.messaging.setLossChance(1)
        joinMany(stage, "A", 1001, 30)
        stage.sleep(stage.random.range(200, 320))
        for userId = 1005, 1030 do
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 0.15))
        end
        for userId = 1005, 1030 do
            stage.platform.join(userId, "B")
        end
        -- Long enough for a save rotation stretched by the departures to pass a dead-session limit.
        stage.sleep(stage.random.range(300, 700))
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(60, 300))
        stage.platform.notice(1001, "A")
        stage.sleep(300)
    end,
}

return scenario
