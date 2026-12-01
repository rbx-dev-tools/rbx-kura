local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "failedSaveThenTransfer",
    summary = "The writes of a server start failing, a purchase makes one player's save fail at once, and "
        .. "that player then gives, drops and deposits: value cannot move until a save succeeds.",
    proves = { "P2" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(30, 200))
        local restoreUpdates = stage.world.faults.add({ kind = "error", server = "A", op = "UpdateAsync" })
        local restoreSets = stage.world.faults.add({ kind = "error", server = "A", op = "SetAsync" })
        -- A purchase asks for a save now, which fails.
        stage.platform.purchase(1001)
        stage.sleep(stage.random.range(2, 10))
        for _ = 1, 5 do
            stage.act("A", 1001, "gift")
            stage.act("A", 1001, "depositCoins")
            stage.act("A", 1001, "drop")
            stage.sleep(stage.random.range(0.5, 3))
        end
        stage.sleep(stage.random.range(30, 120))
        restoreUpdates()
        restoreSets()
        stage.sleep(400)
    end,
}

return scenario
