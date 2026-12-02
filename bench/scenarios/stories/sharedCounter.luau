local ScenarioTypes = require("../ScenarioTypes")
local runSharedStory = require("../runSharedStory")

local scenario: ScenarioTypes.Scenario = {
    name = "sharedCounter",
    summary = "Servers add to a global counter under writes that fail before and after they land, a crash and a freeze: each addition counted once at most.",
    proves = { "P6" },
    needs = { "shared" },
    lossless = false,
    run = function(stage)
        runSharedStory(stage, { "hatch" })
    end,
}

return scenario
