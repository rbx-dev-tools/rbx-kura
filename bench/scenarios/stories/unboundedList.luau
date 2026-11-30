local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "unboundedList",
    summary = "A player keeps writing notes of 400 KB until the profile passes the 4 MB a key can hold, "
        .. "then changes server.",
    proves = { "E7" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(stage.random.range(20, 60))
        local text = string.rep("x", 400_000)
        for _ = 1, 12 do
            stage.act("A", 1001, "note", { text = text })
            stage.sleep(stage.random.range(5, 20))
        end
        stage.sleep(400)
        stage.platform.leave(1001)
        stage.sleep(5)
        stage.platform.join(1001, "B")
        stage.sleep(120)
    end,
}

return scenario
