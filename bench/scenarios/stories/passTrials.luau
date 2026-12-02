local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "passTrials",
    summary = "Four players and the game pass, while one check of the platform in four fails: a "
        .. "trial that ends with the player away, a trial bought during play on a server that then "
        .. "crashes, a pass bought away, and a player with no pass. Only a pass bought gives its "
        .. "permanent good, once, wherever the player plays next.",
    proves = { "T7", "E2" },
    needs = { "passes", "teleport" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        stage.server("C")
        stage.platform.setPassFailures(0.25)
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(10, 40))

        -- A trial, then its end with the player away: nothing permanent.
        stage.platform.setPass(1001, { owned = false, active = true }, true)
        stage.sleep(stage.random.range(20, 60))
        stage.platform.leave(1001)
        stage.platform.setPass(1001, { owned = false, active = false }, false)
        stage.sleep(stage.random.range(5, 20))
        stage.platform.join(1001, "B")

        -- A trial bought during play: granted once, then the server crashes around the save.
        stage.platform.setPass(1002, { owned = false, active = true }, true)
        stage.sleep(stage.random.range(10, 30))
        stage.platform.setPass(1002, { owned = true, active = true }, true)
        stage.sleep(stage.random.range(2, 15))
        a.crash()
        for userId = 1002, 1004 do
            stage.platform.leave(userId, true)
            stage.platform.join(userId, "B")
        end
        stage.sleep(stage.random.range(30, 60))
        stage.platform.teleport(1002, "C")

        -- Bought while away: granted at the next load.
        stage.platform.leave(1003)
        stage.platform.setPass(1003, { owned = true, active = true }, false)
        stage.sleep(stage.random.range(5, 20))
        stage.platform.join(1003, "B")
        stage.sleep(120)
    end,
}

return scenario
