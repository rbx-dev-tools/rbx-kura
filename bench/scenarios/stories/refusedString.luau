local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "refusedString",
    summary = "A player writes a note whose bytes are not valid UTF-8, which a data store refuses, then "
        .. "changes server.",
    proves = { "E7" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(stage.random.range(20, 200))
        stage.act("A", 1001, "note", { text = "caf\xE9 \xFF\xFE" })
        stage.sleep(400)
        stage.platform.leave(1001)
        stage.sleep(5)
        stage.platform.join(1001, "B")
        stage.sleep(120)
    end,
}

return scenario
