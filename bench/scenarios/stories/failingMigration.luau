local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "failingMigration",
    summary = "A new build runs two migrations, and the second throws half way; two players meet it, "
        .. "are sent away, and go back to a server of the old build. Another build has a step that "
        .. "leaves the data in a wrong shape and says it succeeded; two more players meet it.",
    proves = { "S2", "S5" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(60, 200))
        stage.server("B", nil, createBuild({ name = "new", migrations = { "stamp", "failing" } }))
        stage.server("C", nil, createBuild({ name = "misshaped", migrations = { "stamp", "misshape" } }))
        for userId = 1001, 1004 do
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 2))
            stage.platform.join(userId, if userId <= 1002 then "B" else "C")
        end
        stage.sleep(60)
        for userId = 1001, 1004 do
            if stage.platform.whereIs(userId) == nil then
                stage.platform.join(userId, "A")
            end
        end
        stage.sleep(200)
    end,
}

return scenario
