-- `releaseRequest`, the taker: load the record while the other server holds it. The load writes
-- a request in the key and polls; it returns when the holder has released.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "releaseRequest"

local function requestTaker(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.releaseRequest
    local met = stage.sync.await("request.held", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "request.held", met = met ~= nil })
    if met == nil then
        return
    end
    local held = stage.load(SCENARIO, player)
    stage.snapshot(SCENARIO, "taken", player)
    if held ~= nil then
        stage.add(player, 0, stage.role)
        stage.wait(CoreRunFormat.TAKER_HOLD_SECONDS)
        stage.release(SCENARIO, held)
        stage.snapshot(SCENARIO, "released", player)
    end
end

return requestTaker
