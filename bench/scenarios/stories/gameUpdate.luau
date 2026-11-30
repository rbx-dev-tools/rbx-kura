local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")
local replaceServer = require("../replaceServer")

local scenario: ScenarioTypes.Scenario = {
    name = "gameUpdate",
    summary = "A game update: the two servers of the old build shut down one after the other, and their "
        .. "players reconnect within seconds to servers of the new build.",
    proves = { "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        local old, new = createBuild({ name = "old" }), createBuild({ name = "new" })
        stage.server("A", nil, old)
        stage.server("B", nil, old)
        joinMany(stage, "A", 1001, 5)
        joinMany(stage, "B", 1006, 5)
        stage.sleep(stage.random.range(60, 400))
        stage.server("C", nil, new)
        stage.server("D", nil, new)
        replaceServer(stage, "A", "C", 1001, 1005)
        stage.sleep(stage.random.range(0, 20))
        replaceServer(stage, "B", "D", 1006, 1010)
        stage.sleep(300)
    end,
}

return scenario
