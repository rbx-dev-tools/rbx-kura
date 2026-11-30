local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "refund",
    summary = "Two purchases are refunded, one while its buyer is connected and one while the buyer is "
        .. "away: each withdrawal must be in the profile once.",
    proves = { "T6" },
    needs = { "refunds" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(30, 100))
        local connected = stage.platform.purchase(1001)
        local away = stage.platform.purchase(1002)
        stage.sleep(stage.random.range(20, 60))
        if connected ~= nil then
            stage.tools.refund(1001, connected)
        end
        stage.platform.leave(1002)
        stage.sleep(10)
        if away ~= nil then
            stage.tools.refund(1002, away)
        end
        stage.sleep(60)
        stage.platform.join(1002, "A")
        stage.sleep(200)
    end,
}

return scenario
