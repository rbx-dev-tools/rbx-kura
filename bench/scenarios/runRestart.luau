-- The story of an announced restart (requirement E8): fifty players on a server, the platform
-- announces its restart, the players stay until the server sends them away and then join another
-- server at once, and the server closes at the announced time or a little after. With `slow`,
-- every data store call takes one to three seconds from the announcement on.
local ScenarioTypes = require("./ScenarioTypes")
local joinMany = require("./joinMany")

local FIRST, COUNT = 1001, 50

local function runRestart(stage: ScenarioTypes.Stage, slow: boolean)
    local restarting = stage.server("A")
    stage.server("B")
    joinMany(stage, "A", FIRST, COUNT)
    stage.sleep(stage.random.range(120, 400))
    if slow then
        stage.world.faults.latency.min, stage.world.faults.latency.max = 1, 3
    end
    local notice = stage.random.range(120, 600)
    restarting.announceRestart(notice)
    -- A restart may come a little after the time announced, never before.
    local closesAt = stage.world.scheduler.now() + notice + stage.random.range(0, 20)
    while stage.world.scheduler.now() < closesAt do
        stage.sleep(1)
        for userId = FIRST, FIRST + COUNT - 1 do
            if stage.platform.whereIs(userId) == nil then
                stage.platform.join(userId, "B")
            end
        end
    end
    stage.platform.gameOf("A").shutdown()
    stage.sleep(120)
end

return runRestart
