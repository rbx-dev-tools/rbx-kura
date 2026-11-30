local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "validateBrokenForAll",
    summary = "A build whose validation refuses every record is deployed on one server; six players "
        .. "arrive there, are sent away, and go back to a server of the good build.",
    proves = { "I4" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 6)
        stage.sleep(stage.random.range(60, 200))
        stage.server("B", nil, createBuild({ name = "broken", brokenValidate = true }))
        for userId = 1001, 1006 do
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 2))
            stage.platform.join(userId, "B")
        end
        stage.sleep(60)
        for userId = 1001, 1006 do
            if stage.platform.whereIs(userId) == nil then
                stage.platform.join(userId, "A")
            end
        end
        stage.sleep(200)
    end,
}

return scenario
