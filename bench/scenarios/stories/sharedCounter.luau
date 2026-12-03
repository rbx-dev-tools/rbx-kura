local ScenarioTypes = require("../ScenarioTypes")
local runSharedStory = require("../runSharedStory")

local scenario: ScenarioTypes.Scenario = {
    name = "sharedCounter",
    summary = "Players add to a counter through their records under writes that fail before and after they land, a crash and a freeze: each addition counted once at most.",
    proves = { "P6" },
    needs = { "shared" },
    lossless = false,
    run = function(stage)
        runSharedStory(stage, { "hatch" })
    end,
}

return scenario
