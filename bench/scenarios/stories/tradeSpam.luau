local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "tradeSpam",
    summary = "One player asks for nine hundred deposits of one coin in a minute, an action that writes at "
        .. "once: the request budget every player of the server saves with must not run dry.",
    proves = { "E6" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(20, 40))
        -- Coins to spend.
        stage.onServer("A", function()
            for _ = 1, 150 do
                stage.platform.gameOf("A").act(1001, "earn")
            end
        end)
        local actions = 900
        local lowest = math.huge
        stage.world.history.record({ kind = "burstStart", server = "A", user = 1001 })
        for index = 1, actions do
            stage.act("A", 1001, "depositCoins", { amount = 1 })
            if index % 15 == 0 then
                stage.sleep(1)
                lowest = math.min(lowest, a.budget.available("UpdateAsync"), a.budget.available("SetIncrementAsync"))
            end
        end
        stage.world.history.record({
            kind = "burstEnd",
            server = "A",
            user = 1001,
            amount = lowest,
            detail = tostring(actions),
        })
        stage.sleep(180)
    end,
}

return scenario
