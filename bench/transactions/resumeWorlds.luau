-- Finishes the worlds a player's index lists as "creating" (`createWorldFor`, two instances, with
-- the module): for each, the world is created for its owner and that save confirmed, then the
-- entry turns "ready". What a game runs once the player's record is loaded, and right after the
-- intent is saved. Yields. Idempotent: `Realm.found` leaves a world already created for the same
-- owner as it is, so a world whose creation was confirmed and whose entry was not is not created
-- again. Does nothing on a naive server, nor on one that holds players and worlds in one instance
-- (a transaction leaves no entry "creating").
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local holdWorld = require("./holdWorld")
local saveConfirmed = require("./saveConfirmed")
local shaped = require("../transfers/shaped")
local worldSide = require("./worldSide")

local SAMPLE: TransferGameTypes.Realm = { worlds = {}, next = 0, owner = 0, founded = 0 }

local function resumeWorlds(node: TradeTypes.Node, userId: number)
    if node.library == "naive" then
        return
    end
    local players = node.base.core
    local data = players.read(userId, "realm")
    if data == nil then
        return
    end
    local creating: { string } = {}
    for world, state in shaped(SAMPLE, data).worlds do
        if state == "creating" then
            table.insert(creating, world)
        end
    end
    table.sort(creating)

    for _, worldId in creating do
        local worlds = worldSide(node, worldId)
        local world = holdWorld(node, worldId)
        if world == nil or not worlds.apply(worldId, "Realm.found", { owner = userId }).ok then
            continue
        end
        local session = node.base.sessions[userId]
        if
            saveConfirmed(worlds, world)
            and session ~= nil
            and players.apply(userId, "Realm.ready", { world = worldId }).ok
        then
            saveConfirmed(players, session)
        end
    end
end

return resumeWorlds
