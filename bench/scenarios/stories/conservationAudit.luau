local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "conservationAudit",
    summary = "Ten minutes of ordinary play on two servers, with one change of server and no failure: "
        .. "the coins the audit reported add up to what the store holds.",
    proves = { "A4", "I2" },
    needs = { "audit" },
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        joinMany(stage, "B", 1005, 2)
        stage.sleep(stage.random.range(300, 600))
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 3))
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(200, 400))
    end,
}

return scenario
