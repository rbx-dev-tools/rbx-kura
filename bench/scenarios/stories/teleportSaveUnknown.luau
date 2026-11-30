local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "teleportSaveUnknown",
    summary = "The write that saves and releases a teleported player raises, landed or not: the "
        .. "teleport is cancelled, and the player keeps a session here, loaded again when the release had landed.",
    proves = { "E9", "E1", "E2" },
    needs = { "teleport" },
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        for userId = 1001, 1004 do
            stage.sleep(stage.random.range(15, 90))
            stage.world.faults.add({
                -- The write landed and the call raised, or the call raised with nothing written.
                kind = if stage.random.chance(0.5) then "committedError" else "error",
                op = "UpdateAsync",
                server = "A",
                key = stage.adapter.keyOf(userId),
                count = 1,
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
