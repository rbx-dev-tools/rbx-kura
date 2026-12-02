local ScenarioTypes = require("../ScenarioTypes")
local runSharedStory = require("../runSharedStory")

local scenario: ScenarioTypes.Scenario = {
    name = "sharedMembers",
    summary = "Players join and leave a guild of six from three servers under failing writes, a crash and a freeze: the guild and the records agree.",
    proves = { "P6" },
    needs = { "shared" },
    lossless = false,
    run = function(stage)
        runSharedStory(stage, { "toggle", "toggle", "deposit" })
    end,
}

return scenario
