-- The story of a DataStore outage of `seconds` for the whole experience: players keep playing, one
-- leaves for another server during the outage, one leaves and only comes back after it.
local ScenarioTypes = require("./ScenarioTypes")
local joinMany = require("./joinMany")

local function runOutage(stage: ScenarioTypes.Stage, seconds: number)
    stage.server("A")
    stage.server("B")
    joinMany(stage, "A", 1001, 6)
    stage.sleep(stage.random.range(60, 400))
    local restore = stage.world.faults.add({ kind = "error" })
    local early = stage.random.range(5, seconds / 2)
    stage.sleep(early)
    stage.platform.leave(1001)
    stage.sleep(stage.random.range(0, 5))
    stage.platform.join(1001, "B")
    stage.platform.leave(1002)
    stage.sleep(seconds - early)
    restore()
    stage.sleep(stage.random.range(5, 120))
    stage.platform.join(1002, "B")
    stage.sleep(700)
end

return runOutage
