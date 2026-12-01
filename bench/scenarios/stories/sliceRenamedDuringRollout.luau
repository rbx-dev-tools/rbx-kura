local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "sliceRenamedDuringRollout",
    summary = "Two builds are live during a rollout, and the new one renames the slice of the game's "
        .. "data; players play, give and move between the builds, and the old build meets records "
        .. "the new one moved.",
    proves = { "S6", "S3" },
    needs = {},
    lossless = true,
    run = function(stage)
        local names = { "A", "B" }
        stage.server("A", nil, createBuild({ name = "old" }))
        stage.server("B", nil, createBuild({ name = "renamed", migrations = { "renameGame" } }))
        joinMany(stage, "A", 1001, 4)
        joinMany(stage, "B", 1005, 2)
        stage.sleep(stage.random.range(30, 120))
        for _ = 1, 12 do
            stage.sleep(stage.random.range(10, 60))
            local userId = stage.random.integer(1001, 1006)
            if stage.platform.whereIs(userId) ~= nil then
                stage.platform.leave(userId)
                stage.sleep(stage.random.range(0, 3))
            end
            stage.platform.join(userId, names[stage.random.integer(1, #names)])
        end
        stage.sleep(30)
        -- The rollout ends: whoever the old build sent away comes back on the new one.
        for userId = 1001, 1006 do
            if stage.platform.whereIs(userId) == nil then
                stage.platform.join(userId, "B")
            end
        end
        stage.sleep(200)
    end,
}

return scenario
