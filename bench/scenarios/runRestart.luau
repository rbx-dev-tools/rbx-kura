-- The story of an announced restart (requirement E8): fifty players on a server, the platform
-- announces its restart, the players stay and keep playing, and the server closes at the
-- announced time or after it: up to `late` seconds after, since a restart may come well after
-- the time announced. The players then join another server at once. With `slow`, every data
-- store call takes one to three seconds from the announcement on.
local ScenarioTypes = require("./ScenarioTypes")
local joinMany = require("./joinMany")

local FIRST, COUNT = 1001, 50

local function runRestart(stage: ScenarioTypes.Stage, slow: boolean, late: number)
    local restarting = stage.server("A")
    stage.server("B")
    joinMany(stage, "A", FIRST, COUNT)
    stage.sleep(stage.random.range(120, 400))
    if slow then
        stage.world.faults.latency.min, stage.world.faults.latency.max = 1, 3
    end
    local notice = stage.random.range(120, 600)
    restarting.announceRestart(notice)
    -- A restart never comes before the time announced.
    stage.sleep(notice + stage.random.range(0, late))
    stage.platform.gameOf("A").shutdown()
    -- The close sent everyone away: each player joins the next server at once.
    for _ = 1, 120 do
        for userId = FIRST, FIRST + COUNT - 1 do
            if stage.platform.whereIs(userId) == nil then
                stage.platform.join(userId, "B")
            end
        end
        stage.sleep(1)
    end
end

return runRestart
