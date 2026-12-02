local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "repairWhileLoading",
    summary = "The coins of a stored profile are replaced by text; the player is refused on one "
        .. "server, then an admin repairs the record from its quarantine copy while the player joins "
        .. "another server: the repair lands only over the corrupt value, and the player then plays "
        .. "on a record that adds up.",
    proves = { "I4" },
    needs = { "repair" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        stage.server("C")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(30, 120))
        stage.platform.leave(1001)
        stage.sleep(10)
        stage.tamper(1001, function(data)
            data.coins = "many"
        end)
        -- A repair before any load has kept a copy finds nothing to repair.
        stage.tools.repair(1001)
        stage.platform.join(1001, "B")
        stage.sleep(stage.random.range(10, 40))
        -- The player tries another server as the admin repairs.
        stage.platform.join(1001, "C")
        stage.sleep(stage.random.range(0, 2))
        stage.tools.repair(1001)
        stage.sleep(stage.random.range(10, 30))
        if stage.platform.whereIs(1001) == nil then
            stage.platform.join(1001, "A")
        end
        stage.sleep(60)
        -- A second repair finds a record that loads: it writes nothing.
        stage.tools.repair(1001)
        stage.sleep(120)
    end,
}

return scenario
