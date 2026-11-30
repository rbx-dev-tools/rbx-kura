local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")
local replaceServer = require("../replaceServer")

local scenario: ScenarioTypes.Scenario = {
    name = "rollbackAfterPartialMigration",
    summary = "A build with a migration reaches one server, one player in ten loads there, and the "
        .. "deployment is rolled back: that server shuts down and everyone is on the old build again.",
    proves = { "S3" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 10)
        stage.sleep(stage.random.range(60, 200))
        stage.server("B", nil, createBuild({ name = "new", migrations = { "stamp" } }))
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 3))
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(30, 120))
        replaceServer(stage, "B", "A", 1001, 1001)
        stage.sleep(60)
        -- A player who never saw the new build changes server as usual.
        stage.server("C")
        stage.platform.leave(1002)
        stage.sleep(stage.random.range(0, 3))
        stage.platform.join(1002, "C")
        stage.sleep(200)
    end,
}

return scenario
