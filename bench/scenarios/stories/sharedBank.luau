local ScenarioTypes = require("../ScenarioTypes")
local runSharedStory = require("../runSharedStory")

local scenario: ScenarioTypes.Scenario = {
    name = "sharedBank",
    summary = "Players deposit into and withdraw from a guild bank from three servers under failing writes, a crash and a freeze: no coin created or lost.",
    proves = { "P6" },
    needs = { "shared" },
    lossless = false,
    run = function(stage)
        runSharedStory(stage, { "deposit", "deposit", "withdraw" })
    end,
}

return scenario
