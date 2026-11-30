local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "replayedDelivery",
    summary = "A player sends gifts to a player of another server, who then leaves; most deliveries "
        .. "land and raise, so the sender delivers again: each gift is credited once.",
    proves = { "T3", "E2" },
    needs = { "transfers" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        joinMany(stage, "B", 1003, 1)
        stage.sleep(stage.random.range(30, 120))
        local restore = stage.world.faults.add({
            kind = "committedError",
            op = "UpdateAsync",
            server = "A",
            key = stage.adapter.keyOf(1003),
            chance = 0.7,
        })
        for index = 1, 6 do
            stage.act("A", 1001, "gift", { other = 1003, amount = 5 })
            stage.sleep(stage.random.range(3, 15))
            if index == 3 then
                stage.platform.leave(1003)
            end
        end
        restore()
        stage.sleep(60)
        stage.platform.join(1003, "A")
        stage.sleep(300)
    end,
}

return scenario
