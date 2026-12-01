local ScenarioTypes = require("../ScenarioTypes")
local runRestart = require("../runRestart")

local scenario: ScenarioTypes.Scenario = {
    name = "restartAnnounced",
    summary = "The platform announces the restart of a server with fifty players, and the restart comes up "
        .. "to five minutes after the announced time: every record is saved at the announcement and again as "
        .. "the time nears, the players who stay keep saving, and the close releases every record.",
    proves = { "E8", "P4" },
    needs = { "restart" },
    lossless = true,
    run = function(stage)
        runRestart(stage, false, 300)
    end,
}

return scenario
