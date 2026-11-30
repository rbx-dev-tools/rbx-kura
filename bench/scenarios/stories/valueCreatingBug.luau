local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "valueCreatingBug",
    summary = "One server runs a build whose earns give a thousand coins that nothing accounts for: "
        .. "the audit must show it within a day.",
    proves = { "I3" },
    needs = { "audit" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B", nil, createBuild({ name = "leaky", leak = 1000 }))
        joinMany(stage, "A", 1001, 3)
        joinMany(stage, "B", 1004, 3)
        stage.sleep(600)
    end,
}

return scenario
