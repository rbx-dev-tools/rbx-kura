local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "frozenServer",
    summary = "A server freezes, its players move on, then it resumes with all its threads. "
        .. "Messages sent to it while frozen are lost.",
    proves = { "P1", "P2", "P3" },
    needs = {},
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 4)
        stage.sleep(stage.random.range(60, 600))
        a.freeze()
        -- The clients of a frozen server time out, and two of the players join another server.
        stage.sleep(stage.random.range(20, 40))
        for userId = 1001, 1004 do
            stage.platform.leave(userId, true)
        end
        stage.platform.join(1001, "B")
        stage.platform.join(1002, "B")
        stage.sleep(stage.random.range(30, 400))
        a.thaw()
        -- The resumed server finds its connections gone a little after its threads run again.
        for userId = 1001, 1004 do
            stage.sleep(stage.random.range(0, 1.5))
            stage.platform.notice(userId, "A")
        end
        stage.sleep(700)
    end,
}

return scenario
