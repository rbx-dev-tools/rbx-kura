local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "erasureWhileHeld",
    summary = "An erasure on request is tried while the player plays, after a move to another "
        .. "server, while gifts are on their way to them, and as they leave; another player's "
        .. "server crashes before theirs is erased: no live session loses its record, nothing of "
        .. "an erased player is written again, and each comes back as a new player.",
    proves = { "X5", "P1" },
    needs = { "erasure", "teleport" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(30, 120))
        stage.tools.erase(1001)
        stage.platform.teleport(1001, "B")
        stage.sleep(stage.random.range(1, 8))
        stage.tools.erase(1001)
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 3))
        for _ = 1, 5 do
            if stage.tools.erase(1001) then
                break
            end
            stage.sleep(stage.random.range(5, 15))
        end

        stage.sleep(stage.random.range(5, 30))
        a.crash()
        stage.platform.leave(1002, true)
        for _ = 1, 5 do
            if stage.tools.erase(1002) then
                break
            end
            stage.sleep(stage.random.range(10, 30))
        end
        for userId = 1003, 1004 do
            if stage.platform.whereIs(userId) == "A" then
                stage.platform.leave(userId, true)
                stage.platform.join(userId, "B")
            end
        end
        stage.sleep(30)
        stage.platform.join(1001, "B")
        stage.platform.join(1002, "B")
        stage.sleep(120)
    end,
}

return scenario
