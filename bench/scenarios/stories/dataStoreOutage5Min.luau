local ScenarioTypes = require("../ScenarioTypes")
local runOutage = require("../runOutage")

local scenario: ScenarioTypes.Scenario = {
    name = "dataStoreOutage5Min",
    summary = "Every data store call of the experience fails for five minutes.",
    proves = { "P5", "E5" },
    needs = {},
    lossless = false,
    run = function(stage)
        runOutage(stage, 300)
    end,
}

return scenario
