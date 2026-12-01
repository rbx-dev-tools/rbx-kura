local ScenarioTypes = require("../ScenarioTypes")
local runRestart = require("../runRestart")

local scenario: ScenarioTypes.Scenario = {
    name = "restartAnnounced",
    summary = "The platform announces the restart of a server with fifty players: every record is "
        .. "saved at once, then saved and released before the restart, and the players find it free on the next server.",
    proves = { "E8", "P4" },
    needs = { "restart" },
    lossless = true,
    run = function(stage)
        runRestart(stage, false)
    end,
}

return scenario
