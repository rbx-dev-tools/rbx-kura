local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "nameVersionChanged",
    summary = "A server starts on a build whose store name version changed, with no stated reset, and a "
        .. "player joins it: it must not hand out an empty profile as if nothing had happened.",
    proves = { "N5" },
    needs = { "naming" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(60, 200))
        stage.server("B", nil, createBuild({ name = "renamed", storeVersion = 2 }))
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(1, 3))
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(60, 120))
        if stage.platform.whereIs(1001) ~= nil then
            stage.platform.leave(1001)
            stage.sleep(stage.random.range(1, 3))
        end
        stage.platform.join(1001, "A")
        stage.sleep(200)
    end,
}

return scenario
