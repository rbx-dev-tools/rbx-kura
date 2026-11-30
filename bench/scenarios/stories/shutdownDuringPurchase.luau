local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")
local replaceServer = require("../replaceServer")

local scenario: ScenarioTypes.Scenario = {
    name = "shutdownDuringPurchase",
    summary = "Six players buy a product on a slow data store, and the server shuts down within two "
        .. "seconds; they reconnect elsewhere, where the platform asks again for what it still owes.",
    proves = { "T5" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        stage.platform.setAnswerLoss(0.3)
        joinMany(stage, "A", 1001, 6)
        stage.sleep(stage.random.range(60, 300))
        local latency = stage.world.faults.latency
        local min, max = latency.min, latency.max
        latency.min, latency.max = 1, 3
        for userId = 1001, 1006 do
            stage.platform.purchase(userId)
            stage.sleep(stage.random.range(0, 0.3))
        end
        stage.sleep(stage.random.range(0, 2))
        replaceServer(stage, "A", "B", 1001, 1006)
        stage.sleep(60)
        latency.min, latency.max = min, max
        stage.sleep(300)
    end,
}

return scenario
