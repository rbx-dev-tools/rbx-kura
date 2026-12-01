local ScenarioTypes = require("../ScenarioTypes")
local runRestart = require("../runRestart")

local scenario: ScenarioTypes.Scenario = {
    name = "restartAnnouncedSlowStore",
    summary = "The same announced restart while every data store call takes one to three seconds: "
        .. "the releases still land before the restart.",
    proves = { "E8", "E4" },
    needs = { "restart" },
    lossless = true,
    run = function(stage)
        runRestart(stage, true)
    end,
}

return scenario
