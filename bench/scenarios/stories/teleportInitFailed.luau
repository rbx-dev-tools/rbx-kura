local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "teleportInitFailed",
    summary = "A teleport fails after the record was released: the call to the platform raises, or "
        .. "it returns and TeleportInitFailed follows. The player never left and is loaded again here.",
    proves = { "E9", "P4" },
    needs = { "teleport" },
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        for userId = 1001, 1004 do
            stage.sleep(stage.random.range(15, 90))
            stage.platform.teleport(userId, "B", if stage.random.chance(0.5) then "raise" else "initFailed")
            -- The player never left: once loaded again they go on playing where they are.
            stage.sleep(stage.random.range(5, 25))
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
