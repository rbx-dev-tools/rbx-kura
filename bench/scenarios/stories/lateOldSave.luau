local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "lateOldSave",
    summary = "One save of each player raises while its write is still on its way, and lands 3 to "
        .. "25 seconds later (`lateCommit`), after the newer saves of the same session; the players "
        .. "then change server: the late copy of the old save must change nothing.",
    proves = { "E2", "E1", "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        local world, random = stage.world, stage.random
        stage.server("A")
        stage.server("B")
        world.faults.lateness.min, world.faults.lateness.max = 3, 25
        joinMany(stage, "A", 1001, 3)
        for userId = 1001, 1003 do
            stage.sleep(random.range(10, 40))
            -- The next write of the player's key from A: a renewal or a save, never a load here.
            world.faults.add({
                kind = "lateCommit",
                op = "UpdateAsync",
                server = "A",
                key = stage.adapter.keyOf(userId),
                count = 1,
            })
        end
        -- Every late copy has landed by now, and each session saved again after it.
        stage.sleep(random.range(40, 60))
        for userId = 1001, 1003 do
            stage.platform.leave(userId)
            stage.sleep(random.range(0, 3))
            stage.platform.join(userId, "B")
        end
        stage.sleep(200)
    end,
}

return scenario
