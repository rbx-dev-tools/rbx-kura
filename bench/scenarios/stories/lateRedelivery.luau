local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "lateRedelivery",
    summary = "The first delivery of a gift is held on its way for about a minute while a second gift "
        .. "follows; the late copy lands after everything else and must change nothing.",
    proves = { "E2", "T3" },
    needs = { "transfers" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 2)
        joinMany(stage, "B", 1003, 1)
        stage.sleep(stage.random.range(30, 120))
        stage.world.faults.add({
            kind = "delay",
            op = "UpdateAsync",
            server = "A",
            key = stage.adapter.keyOf(1003),
            seconds = stage.random.range(40, 90),
            count = 1,
        })
        stage.act("A", 1001, "gift", { other = 1003, amount = 7 })
        stage.sleep(2)
        stage.act("A", 1001, "gift", { other = 1003, amount = 3 })
        stage.sleep(150)
        stage.platform.leave(1003)
        stage.sleep(5)
        stage.platform.join(1003, "A")
        stage.sleep(200)
    end,
}

return scenario
