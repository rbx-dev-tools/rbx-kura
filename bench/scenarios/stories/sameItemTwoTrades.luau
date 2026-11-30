local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "sameItemTwoTrades",
    summary = "Two players buy the same item from a third at the same instant, and half the time the "
        .. "server then crashes: the item ends in one place and each trade is whole or absent.",
    proves = { "T2", "I1" },
    needs = { "transactions" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(20, 60))
        stage.act("A", 1001, "mint")
        stage.act("A", 1002, "earn")
        stage.act("A", 1003, "earn")
        stage.sleep(0.1)
        stage.act("A", 1002, "trade", { other = 1001 })
        stage.act("A", 1003, "trade", { other = 1001 })
        stage.sleep(stage.random.range(0, 3))
        if stage.random.chance(0.5) then
            a.crash()
            for userId = 1001, 1003 do
                stage.platform.leave(userId, true)
                stage.platform.join(userId, "B")
            end
        end
        stage.sleep(200)
    end,
}

return scenario
