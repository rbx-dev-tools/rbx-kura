local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "shutdownDuringPurchase",
    summary = "Six players buy while every data store call takes up to three seconds, and the "
        .. "server shuts down within two seconds; the receipts are replayed on another server.",
    proves = { "E2", "E4", "T5" },
    needsTransact = false,
    run = function(stage)
        local faults = stage.world.faults
        local fast = { min = faults.latency.min, max = faults.latency.max }
        stage.server("A")
        stage.server("B")
        stage.platform.setAnswerLoss(0.3)
        joinMany(stage, "A", 1001, 6)
        stage.sleep(stage.random.range(30, 120))
        faults.latency.min, faults.latency.max = 0.5, 3
        for userId = 1001, 1006 do
            stage.platform.purchase(userId)
            stage.sleep(stage.random.range(0, 0.4))
        end
        stage.sleep(stage.random.range(0, 2))
        -- Some purchases are still being saved, and a player buys while the server closes.
        stage.platform.purchase(stage.random.integer(1001, 1006))
        stage.platform.gameOf("A").shutdown()
        faults.latency.min, faults.latency.max = fast.min, fast.max
        for userId = 1001, 1006 do
            stage.platform.leave(userId, true)
            stage.sleep(stage.random.range(0, 2))
            stage.platform.join(userId, "B")
        end
        stage.sleep(120)
    end,
}

return scenario
