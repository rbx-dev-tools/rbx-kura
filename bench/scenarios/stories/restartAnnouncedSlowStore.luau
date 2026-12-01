local ScenarioTypes = require("../ScenarioTypes")
local runRestart = require("../runRestart")

local scenario: ScenarioTypes.Scenario = {
    name = "restartAnnouncedSlowStore",
    summary = "The same announced restart while every data store call takes one to three seconds, the "
        .. "restart coming within twenty seconds of the announced time: both saves still land, and the close "
        .. "releases every record.",
    proves = { "E8", "E4" },
    needs = { "restart" },
    lossless = true,
    run = function(stage)
        runRestart(stage, true, 20)
    end,
}

return scenario
