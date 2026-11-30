local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "unknownSliceKept",
    summary = "A stored profile holds a slice this build does not declare (another place wrote it); the "
        .. "player plays on two servers: the slice must still be there.",
    proves = { "S1" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(60, 200))
        stage.platform.leave(1001)
        stage.sleep(10)
        stage.tamper(1001, function(data)
            data.pets = { dragon = 3 }
        end)
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(60, 200))
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 3))
        stage.platform.join(1001, "A")
        stage.sleep(200)
    end,
}

return scenario
