local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "ordinaryActionSpam",
    summary = "A player earns two thousand times in a row, in one thread of the server: no earn may yield, "
        .. "and the run may not cost a single data store request.",
    proves = { "A1", "E6" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(20, 60))
        local actions = 2000
        stage.onServer("A", function()
            local game = stage.platform.gameOf("A")
            local history = stage.world.history
            history.record({ kind = "spamStart", server = "A", user = 1001, amount = a.requests() })
            for _ = 1, actions do
                game.act(1001, "earn")
            end
            history.record({
                kind = "spamEnd",
                server = "A",
                user = 1001,
                amount = a.requests(),
                detail = tostring(actions),
            })
        end)
        stage.sleep(60)
    end,
}

return scenario
