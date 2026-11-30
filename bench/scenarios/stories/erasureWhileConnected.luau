local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "erasureWhileConnected",
    summary = "A player's record is erased while the player is connected; the server keeps saving, the "
        .. "player leaves, and the same person comes back later as a new player.",
    proves = { "X5" },
    needs = { "erasure" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(60, 300))
        stage.tools.erase(1001)
        stage.sleep(stage.random.range(30, 400))
        if stage.platform.whereIs(1001) ~= nil then
            stage.platform.leave(1001)
        end
        stage.sleep(60)
        stage.platform.join(1001, "B")
        stage.sleep(120)
    end,
}

return scenario
