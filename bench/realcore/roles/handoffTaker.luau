-- `handoff`, the second server: once the first has released, load both records, say what they
-- hold, and release them, each after holding it long enough for the judge to see a late holder.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "handoff"

local function handoffTaker(stage: CoreRunTypes.Stage)
    local met = stage.sync.await("handoff.released", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "handoff.released", met = met ~= nil })
    if met == nil then
        return
    end
    local ids: { CoreRunTypes.Id } = { CoreRunFormat.PLAYERS.handoff, CoreRunFormat.WORLD_ID }
    for _, id in ids do
        local held = stage.load(SCENARIO, id)
        stage.snapshot(SCENARIO, "taken", id)
        if held ~= nil then
            stage.wait(CoreRunFormat.TAKER_HOLD_SECONDS)
            stage.release(SCENARIO, held)
        end
    end
end

return handoffTaker
