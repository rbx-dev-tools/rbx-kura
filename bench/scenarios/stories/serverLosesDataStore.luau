local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "serverLosesDataStore",
    summary = "One server loses the data stores but keeps its players; one of them leaves for a "
        .. "server that still has them.",
    proves = { "P2", "P5" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(60, 400))
        local restore = stage.world.faults.add({ kind = "error", server = "A" })
        stage.sleep(stage.random.range(30, 200))
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 5))
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(300, 700))
        restore()
        stage.sleep(700)
    end,
}

return scenario
