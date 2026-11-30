-- `handoff`, the first server: load, update, save and release a player record and a record of the
-- world, then leave the mark the second server waits for.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "handoff"

local function handoffHolder(stage: CoreRunTypes.Stage)
    local player, world = CoreRunFormat.PLAYERS.handoff, CoreRunFormat.WORLD_ID
    local held = stage.load(SCENARIO, player)
    local chest = stage.load(SCENARIO, world)
    if held ~= nil then
        stage.add(player, CoreRunFormat.HANDOFF_COINS, stage.role)
        stage.settle(SCENARIO, player)
        stage.release(SCENARIO, held)
    end
    if chest ~= nil then
        stage.add(world, CoreRunFormat.WORLD_COINS, stage.role)
        stage.release(SCENARIO, chest)
    end
    stage.snapshot(SCENARIO, "released", player)
    stage.snapshot(SCENARIO, "released", world)
    stage.sync.mark("handoff.released")
end

return handoffHolder
