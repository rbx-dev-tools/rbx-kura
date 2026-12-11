local ScenarioTypes = require("../ScenarioTypes")

local scenario: ScenarioTypes.Scenario = {
    name = "lateAcquire",
    summary = "The first write of each player's load raises while it is still on its way "
        .. "(`lateCommit`), and lands 20 to 25 seconds later; the retry takes the record, the player "
        .. "plays a few seconds and leaves, and the old copy lands on the released record. It must "
        .. "take nothing: the players come back on another server and load at once.",
    proves = { "P1", "E2", "P3" },
    needs = {},
    lossless = true,
    run = function(stage)
        local world, random = stage.world, stage.random
        stage.server("A")
        stage.server("B")
        world.faults.lateness.min, world.faults.lateness.max = 20, 25
        for userId = 1001, 1003 do
            -- The next write of the key from A: write 1 of the load that follows.
            world.faults.add({
                kind = "lateCommit",
                op = "UpdateAsync",
                server = "A",
                key = stage.adapter.keyOf(userId),
                count = 1,
            })
            stage.platform.join(userId, "A")
            stage.sleep(random.range(1, 2))
        end
        -- Each load retried and took the record; each player leaves before the old copy lands.
        stage.sleep(random.range(6, 9))
        for userId = 1001, 1003 do
            stage.platform.leave(userId)
            stage.sleep(random.range(0, 1))
        end
        -- Every old copy has landed by now, on a record released.
        stage.sleep(30)
        for userId = 1001, 1003 do
            stage.platform.join(userId, "B")
            stage.sleep(random.range(0, 2))
        end
        stage.sleep(200)
    end,
}

return scenario
