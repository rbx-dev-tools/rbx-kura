local ScenarioTypes = require("../ScenarioTypes")

local scenario: ScenarioTypes.Scenario = {
    name = "scopedIdPlayer",
    summary = "A player with a ten digit id and one with a thirteen digit id, as a scoped id may be, hop "
        .. "between three servers: each key reads back as its player, and nothing is lost.",
    proves = { "N1", "N2" },
    needs = {},
    lossless = true,
    run = function(stage)
        local names = { "A", "B", "C" }
        local ids = { 1234567890, 5234567890123 }
        for _, name in names do
            stage.server(name)
        end
        for _, userId in ids do
            stage.platform.join(userId, "A")
        end
        stage.sleep(5)
        for _ = 1, 8 do
            stage.sleep(stage.random.range(5, 90))
            local userId = ids[stage.random.integer(1, #ids)]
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
