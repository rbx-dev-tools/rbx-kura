local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "clockSkew",
    summary = "The same departure with working messages, but the wall clocks of the two servers "
        .. "are each off by up to 10 minutes, and their rates by up to 1 percent.",
    proves = { "P3" },
    needs = {},
    lossless = false,
    run = function(stage)
        local random = stage.random
        stage.server("A", { clock = { offset = random.range(-600, 600), drift = random.range(-0.01, 0.01) } })
        stage.server("B", { clock = { offset = random.range(-600, 600), drift = random.range(-0.01, 0.01) } })
        joinMany(stage, "A", 1001, 4)
        stage.sleep(random.range(30, 600))
        stage.platform.leave(1001, true)
        stage.platform.join(1001, "B")
        stage.sleep(random.range(60, 600))
        stage.platform.notice(1001, "A")
        stage.sleep(400)
    end,
}

return scenario
