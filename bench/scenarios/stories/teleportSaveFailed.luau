local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "teleportSaveFailed",
    summary = "The write that saves and releases a teleported player is dropped before it leaves "
        .. "(a full throttle queue): the teleport is cancelled, the player plays on, and is sent later.",
    proves = { "E9", "E1" },
    needs = { "teleport" },
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        for userId = 1001, 1004 do
            stage.sleep(stage.random.range(15, 90))
            stage.world.faults.add({
                kind = "error",
                op = "UpdateAsync",
                server = "A",
                key = stage.adapter.keyOf(userId),
                count = 1,
                message = "304: UpdateAsync request dropped. Request was throttled, but throttled request queue was full.",
            })
            stage.platform.teleport(userId, "B")
            -- The player was not sent: they go on playing where they are.
            stage.sleep(stage.random.range(3, 25))
            stage.act("A", userId, "earn")
            stage.sleep(stage.random.range(1, 20))
            if stage.platform.whereIs(userId) == "A" then
                stage.platform.teleport(userId, "B")
            end
        end
        stage.sleep(120)
    end,
}

return scenario
