-- The renewal period changes with a game update (option `renewSeconds`): servers of the old period
-- and of the new one run side by side, and each freezes in turn while one of its players moves to
-- the other without the frozen server noticing. A holder of the long period still lets value leave
-- up to 85 s after its last renewal, and a taker of the short period, counting its own lease, would
-- take the record after 35 s: it must wait the lease the holder wrote in the record. The frozen
-- server resumes within the long lease. The seed picks the direction of the change.
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

-- The shortest and the longest period the option accepts.
local SHORT, LONG = 10, 30

local scenario: ScenarioTypes.Scenario = {
    name = "renewalPeriodMixed",
    summary = "A game update changes the renewal period: servers of 10 s and of 30 s run side by side, "
        .. "and each freezes in turn while a player of it joins the other one, then resumes within "
        .. "the lease of 30 s. Neither may be taken from while it still lets value leave.",
    proves = { "P3", "P2", "P1" },
    needs = {},
    lossless = false,
    run = function(stage)
        local longFirst = stage.random.integer(0, 1) == 1
        local old = createBuild({ name = "old", renewSeconds = if longFirst then LONG else SHORT })
        local new = createBuild({ name = "new", renewSeconds = if longFirst then SHORT else LONG })
        local servers = { A = stage.server("A", nil, old), B = stage.server("B", nil, new) }
        joinMany(stage, "A", 1001, 4)
        joinMany(stage, "B", 1005, 4)
        stage.sleep(stage.random.range(60, 300))
        for _, move in { { from = "A", to = "B", user = 1001 }, { from = "B", to = "A", user = 1005 } } do
            local frozen = servers[move.from]
            frozen.freeze()
            local before = stage.random.range(1, 15)
            stage.sleep(before)
            stage.platform.leave(move.user, true)
            stage.platform.join(move.user, move.to)
            stage.sleep(stage.random.range(40, 75) - before)
            frozen.thaw()
            stage.sleep(stage.random.range(0, 1.5))
            stage.platform.notice(move.user, move.from)
            stage.sleep(stage.random.range(120, 240))
        end
        stage.sleep(300)
    end,
}

return scenario
