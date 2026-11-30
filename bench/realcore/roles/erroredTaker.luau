-- `erroredSave`, the second server: the record whose release raised after landing is free, and
-- holds everything the first server saved.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "erroredSave"

local function erroredTaker(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.erroredSave
    local met = stage.sync.await("errored.released", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "errored.released", met = met ~= nil })
    if met == nil then
        return
    end
    local held = stage.load(SCENARIO, player)
    if held ~= nil then
        stage.wait(CoreRunFormat.TAKER_HOLD_SECONDS)
        stage.release(SCENARIO, held)
    end
end

return erroredTaker
