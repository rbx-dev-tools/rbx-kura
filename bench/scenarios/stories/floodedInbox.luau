local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "floodedInbox",
    summary = "Six players send a hundred and fifty gifts of one coin to a player who is away, who "
        .. "then comes back: no gift is lost or doubled, and the record still loads.",
    proves = { "T3" },
    needs = { "transfers" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 6)
        stage.platform.join(1009, "A")
        stage.sleep(10)
        stage.platform.leave(1009)
        stage.sleep(stage.random.range(20, 60))
        stage.onServer("A", function()
            for userId = 1001, 1006 do
                for _ = 1, 30 do
                    stage.platform.gameOf("A").act(userId, "earn")
                end
            end
        end)
        for _ = 1, 150 do
            stage.act("A", stage.random.integer(1001, 1006), "gift", { other = 1009, amount = 1 })
            stage.sleep(stage.random.range(0.1, 0.5))
        end
        stage.sleep(60)
        stage.platform.join(1009, "A")
        stage.sleep(300)
    end,
}

return scenario
