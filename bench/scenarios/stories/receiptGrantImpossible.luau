local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "receiptGrantImpossible",
    summary = "A player buys on a server whose saves cannot land, and the server then crashes: the "
        .. "answer must have been NotProcessedYet, never PurchaseGranted.",
    proves = { "T5" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        stage.sleep(stage.random.range(30, 200))
        local restore = stage.world.faults.add({ kind = "error", server = "A" })
        for _ = 1, 3 do
            stage.sleep(stage.random.range(2, 20))
            stage.platform.purchase(1001)
        end
        stage.sleep(stage.random.range(20, 120))
        a.crash()
        restore()
        for userId = 1001, 1002 do
            stage.platform.leave(userId, true)
            stage.platform.join(userId, "B")
        end
        stage.sleep(300)
    end,
}

return scenario
