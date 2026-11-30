local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "stolenReleasedThenOldWrites",
    summary = "The record is taken from a holder that does not know it, the taker releases it, and "
        .. "only then does the old holder save: an absent lock is not its own.",
    proves = { "P1" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        stage.world.messaging.setLossChance(1)
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(20, 100))
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        if stage.waitServed(1001, "B", 120) then
            stage.sleep(stage.random.range(5, 60))
            stage.platform.leave(1001)
        end
        stage.sleep(stage.random.range(2, 20))
        -- The old holder now releases, and its save meets a key with no lock at all.
        stage.platform.notice(1001, "A")
        stage.sleep(60)
        stage.platform.join(1001, "B")
        stage.sleep(120)
    end,
}

return scenario
