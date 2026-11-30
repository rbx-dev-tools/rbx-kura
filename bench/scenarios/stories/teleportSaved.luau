local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "teleportSaved",
    summary = "Players are teleported between three servers through the library: each is sent once "
        .. "their record is saved and released, and the destination loads it with no wait.",
    proves = { "E9", "P4" },
    needs = { "teleport" },
    lossless = true,
    run = function(stage)
        local names = { "A", "B", "C" }
        for _, name in names do
            stage.server(name)
        end
        joinMany(stage, "A", 1001, 6)
        for _ = 1, 14 do
            stage.sleep(stage.random.range(5, 60))
            local userId = stage.random.integer(1001, 1006)
            local from = stage.platform.whereIs(userId)
            if from ~= nil then
                local to = names[stage.random.integer(1, #names)]
                if to ~= from then
                    stage.platform.teleport(userId, to)
                end
            end
        end
        stage.sleep(120)
    end,
}

return scenario
