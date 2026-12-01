local GameTypes = require("../../game/GameTypes")
local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local FIRST, COUNT = 1001, 6
local FATES: { GameTypes.TeleportFate } = { "arrive", "raise", "initFailed" }

local scenario: ScenarioTypes.Scenario = {
    name = "quickRejoinEveryStep",
    summary = "With every data store call taking up to a second and a half, players leave and rejoin "
        .. "the same server at once while a load, a release or a teleport that fails in every way is "
        .. "at any of its steps.",
    proves = { "P4", "P1", "E9" },
    needs = { "teleport" },
    lossless = true,
    run = function(stage)
        stage.server("A")
        stage.server("B")
        joinMany(stage, "A", FIRST, COUNT)
        -- Slow calls, so that every step of the protocol is away long enough to be overtaken.
        stage.world.faults.latency.min, stage.world.faults.latency.max = 0.2, 1.5
        local random = stage.random
        for _ = 1, 8 do
            for userId = FIRST, FIRST + COUNT - 1 do
                stage.sleep(random.range(1, 12))
                local home = stage.platform.whereIs(userId)
                if home == nil then
                    -- Sent away or still on the way: they come back, and the round goes on.
                    stage.platform.join(userId, "A")
                    continue
                end
                local step = random.integer(1, 3)
                if step == 1 then
                    -- During a release: the player is back before it is over.
                    stage.platform.leave(userId)
                    stage.sleep(random.range(0, 3))
                    stage.platform.join(userId, home)
                    -- During the load that follows: gone and back again.
                    stage.sleep(random.range(0, 4))
                    stage.platform.leave(userId)
                    stage.platform.join(userId, home)
                else
                    -- During a teleport: its write may fail, landed or not, and the platform may
                    -- refuse the teleport after the release.
                    if step == 3 then
                        stage.world.faults.add({
                            kind = if random.chance(0.5) then "committedError" else "error",
                            op = "UpdateAsync",
                            server = home,
                            key = stage.adapter.keyOf(userId),
                            count = 1,
                        })
                    end
                    local other = if home == "A" then "B" else "A"
                    stage.platform.teleport(userId, other, FATES[random.integer(1, #FATES)])
                    stage.sleep(random.range(0, 5))
                    if stage.platform.whereIs(userId) == home then
                        stage.platform.leave(userId)
                        stage.platform.join(userId, home)
                    end
                end
            end
        end
        stage.sleep(180)
    end,
}

return scenario
