local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")
local replaceServer = require("../replaceServer")

-- Written on both sides of a merge: the receipts module's version (a purchase lands while the
-- server closes, and the story is there for E2 and E4 as well as T5) and the bench's version (the
-- adapter interface with `needs` and `lossless`, and the shutdown through `replaceServer`).
local scenario: ScenarioTypes.Scenario = {
    name = "shutdownDuringPurchase",
    summary = "Six players buy while every data store call takes up to three seconds, one more buys "
        .. "as the server shuts down within two seconds; they reconnect elsewhere, where the platform "
        .. "asks again for what it still owes.",
    proves = { "E2", "E4", "T5" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        stage.platform.setAnswerLoss(0.3)
        joinMany(stage, "A", 1001, 6)
        stage.sleep(stage.random.range(30, 300))
        local latency = stage.world.faults.latency
        local min, max = latency.min, latency.max
        latency.min, latency.max = 0.5, 3
        for userId = 1001, 1006 do
            stage.platform.purchase(userId)
            stage.sleep(stage.random.range(0, 0.4))
        end
        stage.sleep(stage.random.range(0, 2))
        -- Some purchases are still being saved, and a player buys while the server closes.
        stage.platform.purchase(stage.random.integer(1001, 1006))
        replaceServer(stage, "A", "B", 1001, 1006)
        stage.sleep(60)
        latency.min, latency.max = min, max
        stage.sleep(300)
    end,
}

return scenario
