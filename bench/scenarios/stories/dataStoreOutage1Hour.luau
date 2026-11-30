local ScenarioTypes = require("../ScenarioTypes")
local runOutage = require("../runOutage")

local scenario: ScenarioTypes.Scenario = {
    name = "dataStoreOutage1Hour",
    summary = "Every data store call of the experience fails for an hour.",
    proves = { "P5", "E5" },
    needs = {},
    lossless = false,
    run = function(stage)
        runOutage(stage, 3600)
    end,
}

return scenario
