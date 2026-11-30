local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "failedRead",
    summary = "A player arrives on a server that can neither read nor write that player's key for a "
        .. "while: nothing may be written over the data it could not read.",
    proves = { "E5" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(60, 300))
        stage.platform.leave(1001)
        stage.sleep(5)
        local restore = stage.world.faults.add({ kind = "error", server = "B", key = stage.adapter.keyOf(1001) })
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(20, 90))
        restore()
        stage.sleep(60)
        -- Sent away meanwhile: the player tries again.
        if stage.platform.whereIs(1001) == nil then
            stage.platform.join(1001, "B")
        end
        stage.sleep(200)
    end,
}

return scenario
