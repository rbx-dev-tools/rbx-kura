local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "repeatedSaveFailures",
    summary = "Four writes out of five fail on one server for fifteen minutes, some after they "
        .. "landed; players leave it for another server, and half the time it then crashes.",
    proves = { "E1", "E2", "E3" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(60, 300))
        local restoreErrors = stage.world.faults.add({ kind = "error", server = "A", op = "UpdateAsync", chance = 0.6 })
        local restoreCommitted =
            stage.world.faults.add({ kind = "committedError", server = "A", op = "UpdateAsync", chance = 0.5 })
        stage.sleep(stage.random.range(100, 400))
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 5))
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(100, 500))
        if stage.random.chance(0.5) then
            a.crash()
            for userId = 1002, 1004 do
                stage.platform.leave(userId, true)
                stage.platform.join(userId, "B")
            end
        end
        restoreErrors()
        restoreCommitted()
        stage.sleep(600)
    end,
}

return scenario
