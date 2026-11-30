local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "receiptReplay",
    summary = "Players buy products while the platform misses half the answers and one write in "
        .. "five raises after it landed; receipts are replayed on rejoin, also on another server.",
    proves = { "E2", "T5" },
    needs = {},
    lossless = false,
    run = function(stage)
        local names = { "A", "B" }
        stage.server("A")
        stage.server("B")
        stage.platform.setAnswerLoss(0.5)
        stage.world.faults.add({ kind = "committedError", op = "UpdateAsync", chance = 0.2 })
        joinMany(stage, "A", 1001, 4)
        for _ = 1, 16 do
            stage.sleep(stage.random.range(2, 40))
            local userId = stage.random.integer(1001, 1004)
            if stage.platform.whereIs(userId) == nil then
                stage.platform.join(userId, names[stage.random.integer(1, 2)])
            elseif stage.random.chance(0.3) then
                stage.platform.leave(userId)
                stage.sleep(stage.random.range(0, 3))
                stage.platform.join(userId, names[stage.random.integer(1, 2)])
            else
                stage.platform.purchase(userId)
            end
        end
        stage.sleep(120)
    end,
}

return scenario
