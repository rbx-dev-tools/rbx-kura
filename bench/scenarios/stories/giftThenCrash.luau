local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "giftThenCrash",
    summary = "A gives coins to B, B leaves and is saved, then the server crashes before A is saved.",
    proves = { "T1" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(stage.random.range(30, 250))
        for _ = 1, 3 do
            stage.act("A", 1001, "gift")
            stage.sleep(stage.random.range(0.2, 2))
        end
        stage.platform.leave(1002)
        stage.sleep(stage.random.range(1, 5))
        a.crash()
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        stage.platform.join(1002, "B")
        stage.sleep(300)
    end,
}

return scenario
