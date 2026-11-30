-- `erroredSave`: a save whose call raises after the write landed, then a release that does the
-- same. The core must answer `Unknown` to the first, recognise it as saved at the next write
-- through `lastSession` and the revision, and recognise the release that landed as a release.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "erroredSave"
local LAND_THEN_RAISE: CoreRunTypes.WireStep = { kind = "landThenRaise", seconds = 0 }

local function erroredHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.erroredSave
    local name = stage.playerData.nameOf(player)
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.ERRORED_FIRST_COINS, stage.role)
    stage.wire.plan(name.store, name.key, { LAND_THEN_RAISE })
    stage.save(SCENARIO, player)
    stage.snapshot(SCENARIO, "errored", player)

    stage.add(player, CoreRunFormat.ERRORED_SECOND_COINS, nil)
    stage.settle(SCENARIO, player)
    stage.snapshot(SCENARIO, "resolved", player)

    stage.wire.plan(name.store, name.key, { LAND_THEN_RAISE })
    stage.release(SCENARIO, held)
    stage.emit(SCENARIO, "injected", { raised = stage.wire.raised(name.store, name.key) })
    stage.snapshot(SCENARIO, "released", player)
    stage.sync.mark("errored.released")
end

return erroredHolder
