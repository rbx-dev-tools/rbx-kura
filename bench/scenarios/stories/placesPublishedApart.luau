local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "placesPublishedApart",
    summary = "Two places of the universe run at once, one published with a migration and one without; "
        .. "players teleport between them.",
    proves = { "S3" },
    needs = {},
    lossless = false,
    run = function(stage)
        local names = { "A", "B" }
        stage.server("A", nil, createBuild({ name = "new", migrations = { "stamp" } }))
        stage.server("B", nil, createBuild({ name = "old" }))
        joinMany(stage, "A", 1001, 3)
        joinMany(stage, "B", 1004, 3)
        for _ = 1, 10 do
            stage.sleep(stage.random.range(10, 60))
            local userId = stage.random.integer(1001, 1006)
            if stage.platform.whereIs(userId) ~= nil then
                stage.platform.leave(userId)
                stage.sleep(stage.random.range(0, 3))
            end
            stage.platform.join(userId, names[stage.random.integer(1, #names)])
        end
        stage.sleep(200)
    end,
}

return scenario
