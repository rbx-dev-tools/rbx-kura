-- `releaseRequest`, the holder: load a record, keep it, and wait to be asked for it. The core
-- reads the request at its next renewal, stops value moving, saves and releases by itself: the
-- signals it fires on the way are the events the judge reads. Coins added after the mark must
-- still reach the other server.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "releaseRequest"

local function requestHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.releaseRequest
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.REQUEST_COINS, stage.role)
    stage.settle(SCENARIO, player)
    stage.snapshot(SCENARIO, "held", player)
    stage.sync.mark("request.held")
    stage.add(player, CoreRunFormat.REQUEST_LATE_COINS, nil)

    local released = stage.awaitSignal("released", player, CoreRunFormat.REQUEST_WAIT_SECONDS, nil)
    stage.emit(SCENARIO, "holderEnd", { released = released, canMoveValue = stage.playerData.canMoveValue(player) })
    if not released then
        -- Nobody asked: the record is given back so the rest of the run is not held up.
        stage.release(SCENARIO, held)
    end
end

return requestHolder
