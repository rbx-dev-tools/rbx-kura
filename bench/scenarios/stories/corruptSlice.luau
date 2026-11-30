local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "corruptSlice",
    summary = "The coins of a stored profile are replaced by text; the player joins a server, then "
        .. "another: the record must stay as it is, and nobody plays on it.",
    proves = { "I4" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(60, 200))
        stage.platform.leave(1001)
        stage.sleep(10)
        stage.tamper(1001, function(data)
            data.coins = "many"
        end)
        stage.platform.join(1001, "B")
        stage.sleep(60)
        if stage.platform.whereIs(1001) == nil then
            stage.platform.join(1001, "A")
        end
        stage.sleep(200)
    end,
}

return scenario
