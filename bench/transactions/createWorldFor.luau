-- Creates a world for a player (`docs/transactions.md`, "A world and its index"), on a thread of
-- the server. Yields. The id of the world is chosen by the caller from the player's record
-- (`w<userId>-<n>`, `n` the player's next number): the idempotence key, the same at every retry.
--
-- One instance for players and worlds, or two in one group of the transactions module (design 36):
-- one transaction, the index and the world together
-- (`Realm.claim` and `Realm.found`). Its `Pending` goes into `creation`.
--
-- Two instances that share a store name and no group, with the module: the intent first.
--   1. the player's index lists the world as "creating", and that save is confirmed;
--   2. the world is created for its owner (`Realm.found`, idempotent), and that save is confirmed;
--   3. the player's entry turns "ready".
-- A crash anywhere leaves at worst a "creating" entry, which `resumeWorlds` finishes at the
-- player's next load: steps 2 and 3 again, with the same id. A game shows only "ready" entries.
--
-- Two instances, naive: the index first, as "ready", then the world, and nothing to finish what a
-- crash stopped: an index that points to no world. The scenario must catch it.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local holdWorld = require("./holdWorld")
local resumeWorlds = require("./resumeWorlds")
local saveConfirmed = require("./saveConfirmed")

local function createWorldFor(node: TradeTypes.Node, userId: number, worldId: string, creation: TradeTypes.Creation)
    local players = node.base.core
    local session = node.base.sessions[userId]
    if session == nil then
        return
    end
    if node.split == nil or (node.library == "ours" and not node.options.shareName) then
        if holdWorld(node, worldId) == nil then
            return
        end
        local steps: { KuraTypes.OperationStep } = {
            { kind = "operation", id = userId, operation = "Realm.claim", args = { world = worldId } },
            { kind = "operation", id = worldId, operation = "Realm.found", args = { owner = userId } },
        }
        creation.pending = node.transact(steps)
        return
    end
    if node.library == "naive" then
        if not players.apply(userId, "Realm.claim", { world = worldId }).ok or not saveConfirmed(players, session) then
            return
        end
        local world = holdWorld(node, worldId)
        local split = node.split
        if world ~= nil and split ~= nil and split.core.apply(worldId, "Realm.found", { owner = userId }).ok then
            saveConfirmed(split.core, world)
        end
        return
    end
    if not players.apply(userId, "Realm.intend", { world = worldId }).ok or not saveConfirmed(players, session) then
        -- An intent in memory and not confirmed is saved later, or lost with its session: either
        -- way nothing points to a world yet.
        return
    end
    resumeWorlds(node, userId)
end

return createWorldFor
