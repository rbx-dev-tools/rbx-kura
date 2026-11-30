-- The `taskEnd` measurement, the server that watches: read the record the other task left held
-- a while after that task ended. Released, still renewed or left as it was tells what the end of
-- a task does to a server.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = CoreRunFormat.TASK_END
-- Kept of the time of the task for the last read.
local RESERVE_SECONDS = 10

local function taskEndWatcher(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.taskEnd
    -- The other task has the stale save of `crashTakeover` to make before it gets here.
    local wait = stage.left() - CoreRunFormat.TASK_END_WATCH_SECONDS - RESERVE_SECONDS
    local met = stage.sync.await("end.held", math.min(wait, CoreRunFormat.TASK_END_WAIT_SECONDS))
    stage.emit(SCENARIO, "met", { mark = "end.held", met = met ~= nil })
    if met == nil then
        return
    end
    stage.wait(CoreRunFormat.TASK_END_WATCH_SECONDS)
    stage.snapshot(SCENARIO, "later", player)
end

return taskEndWatcher
