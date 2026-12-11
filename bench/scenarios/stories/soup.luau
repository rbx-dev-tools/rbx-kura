local ScenarioTypes = require("../ScenarioTypes")
local runSoup = require("../runSoup")

local scenario: ScenarioTypes.Scenario = {
    name = "soup",
    summary = "Twenty minutes of everything at once on three servers and ten players: joins, "
        .. "leaves noticed or not, crashes, freezes, short outages and lost messages.",
    proves = { "P1", "P2", "T1", "I1", "E1", "E5" },
    needs = {},
    lossless = false,
    run = function(stage)
        runSoup(stage, { crashRolls = 3, freezeRolls = 5, outageRolls = 3, lossChance = 0.3 }, {})
    end,
}

return scenario
