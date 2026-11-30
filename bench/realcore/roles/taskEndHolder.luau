-- The `taskEnd` measurement, the server whose task ends: load a record, save it, and return
-- without releasing it. What the server does with it afterwards is what the other server reads.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = CoreRunFormat.TASK_END

local function taskEndHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.taskEnd
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, 1, stage.role)
    stage.settle(SCENARIO, player)
    stage.snapshot(SCENARIO, "held", player)
    stage.sync.mark("end.held")
end

return taskEndHolder
