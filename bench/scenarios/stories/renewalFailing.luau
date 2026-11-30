local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "renewalFailing",
    summary = "A holder that is alive and serving cannot write, so its sign of life stops; one of its "
        .. "players joins another server without the holder noticing. It must not be taken from "
        .. "while it still lets value leave.",
    proves = { "P3" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(60, 300))
        local restoreUpdates = stage.world.faults.add({ kind = "error", server = "A", op = "UpdateAsync" })
        local restoreSets = stage.world.faults.add({ kind = "error", server = "A", op = "SetAsync" })
        stage.sleep(stage.random.range(20, 120))
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(120, 400))
        restoreUpdates()
        restoreSets()
        stage.platform.notice(1001, "A")
        stage.sleep(400)
    end,
}

return scenario
