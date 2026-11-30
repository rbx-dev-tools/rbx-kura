local ScenarioTypes = require("../ScenarioTypes")
local frozenServer = require("./frozenServer")

local scenario: ScenarioTypes.Scenario = {
    name = "frozenServerBuffered",
    summary = "The frozen server again, but MessagingService delivers what was sent to it when it resumes.",
    proves = { "P1", "P2", "P3" },
    needs = {},
    lossless = false,
    run = function(stage)
        stage.world.messaging.setDropWhileFrozen(false)
        frozenServer.run(stage)
    end,
}

return scenario
