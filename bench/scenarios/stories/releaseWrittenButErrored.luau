local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "releaseWrittenButErrored",
    summary = "A player leaves; the write that releases the record lands, but the call raises. "
        .. "The player joins another server at once.",
    proves = { "P4", "E1" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        for userId = 1001, 1003 do
            stage.sleep(stage.random.range(20, 200))
            stage.world.faults.add({
                kind = "committedError",
                op = "UpdateAsync",
                server = "A",
                key = stage.adapter.keyOf(userId),
                count = 1,
            })
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 3))
            stage.platform.join(userId, "B")
        end
        stage.sleep(200)
    end,
}

return scenario
