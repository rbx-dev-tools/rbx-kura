local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "switchOffDuringTrade",
    summary = "The switch of the trades is turned off while players of two servers keep asking for "
        .. "trades: once it has taken effect, no trade goes through until it is on again.",
    proves = { "X1", "T2" },
    needs = { "switches", "transactions" },
    lossless = false,
    run = function(stage)
        local names = { "A", "B" }
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        joinMany(stage, "B", 1005, 4)
        stage.sleep(stage.random.range(60, 200))
        local function trades(count: number)
            for _ = 1, count do
                local slot = stage.random.integer(1, #names)
                stage.act(names[slot], 1001 + (slot - 1) * 4 + stage.random.integer(0, 3), "trade")
                stage.sleep(stage.random.range(2, 6))
            end
        end
        trades(5)
        stage.tools.setSwitch("trades", false)
        trades(40)
        stage.tools.setSwitch("trades", true)
        stage.sleep(90)
        trades(5)
        stage.sleep(120)
    end,
}

return scenario
