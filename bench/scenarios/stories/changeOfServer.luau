local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "changeOfServer",
    summary = "Players hop between three servers (teleports), arriving up to five seconds after they left.",
    proves = { "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        local names = { "A", "B", "C" }
        for _, name in names do
            stage.server(name)
        end
        joinMany(stage, "A", 1001, 6)
        for _ = 1, 12 do
            stage.sleep(stage.random.range(5, 90))
            local userId = stage.random.integer(1001, 1006)
            if stage.platform.whereIs(userId) ~= nil then
                stage.platform.leave(userId)
                stage.sleep(stage.random.range(0, 5))
            end
            stage.platform.join(userId, names[stage.random.integer(1, #names)])
        end
        stage.sleep(120)
    end,
}

return scenario
