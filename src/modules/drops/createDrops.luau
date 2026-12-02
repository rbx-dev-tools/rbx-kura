-- Builds the dropped items on an instance of the core and its transfers module (requirement T1,
-- design 11.3): registers its plug-in and returns its API.
--
--   local drops = createDrops(playerData, inbox)
--   local swords = drops.kind({ name = "Bag.item", drop = markDropped, restore = unmark, transfer = handOver })
--   drops.drop(userId, swords, "sword-00f3", { id = "sword-00f3" })
--   local taken = drops.pickUp(otherUserId, "sword-00f3")
local DropFormat = require("./DropFormat")
local DropTypes = require("./DropTypes")
local InboxTypes = require("../inbox/InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local asTable = require("../../libraries/asTable")
local drop = require("./drop")
local kind = require("./kind")
local pickUp = require("./pickUp")
local returnDrops = require("./returnDrops")
local takeBack = require("./takeBack")

local function createDrops(
    playerData: PlayerDataTypes.PlayerData,
    inbox: InboxTypes.Inbox,
    config: DropTypes.Config?
): DropTypes.Drops
    local host = playerData.host
    local state: DropTypes.State = {
        host = host,
        inbox = inbox,
        kinds = {},
        ground = {},
        returnSeconds = (config and config.returnSeconds) or DropFormat.DROP_RETURN_SECONDS,
    }

    host.register({
        name = "drops",
        movesValue = true,
        zones = { DropFormat.ZONE_GROUND },
        -- An owner zone: the snapshot's, and no zone at all when nothing is on the ground.
        merge = function(_: string, _: unknown, memory: unknown, _: PlayerDataTypes.SaveContext): unknown
            local ground = asTable(memory)
            if ground == nil or next(ground) == nil then
                return nil
            end
            return ground
        end,
        resolveOnLoad = function(session: PlayerDataTypes.Session, _: { [string]: unknown }): boolean
            return returnDrops(state, session)
        end,
    })
    -- The ground of this server forgets what a session that ended had dropped: the record still
    -- lists it, and gives it back at its next load.
    host.ended(function(session: PlayerDataTypes.Session)
        for item, dropped in state.ground do
            if dropped.session.sessionId == session.sessionId then
                state.ground[item] = nil
                dropped.cancel()
            end
        end
    end)

    return {
        kind = function<A, D, R>(definition: DropTypes.KindDefinition<A, D, R>): DropTypes.Kind<A>
            return kind(state, definition)
        end,
        drop = function<A>(
            id: PlayerDataTypes.Id,
            declared: DropTypes.Kind<A>,
            item: string,
            args: A
        ): PlayerDataTypes.Result<nil>
            return drop(state, id, declared, item, args)
        end,
        pickUp = function(pickerId: PlayerDataTypes.Id, item: string): PlayerDataTypes.Pending<nil>
            return pickUp(state, pickerId, item)
        end,
        takeBack = function(item: string): PlayerDataTypes.Result<nil>
            return takeBack(state, item)
        end,
        onGround = function(): { [string]: PlayerDataTypes.Id }
            local lying: { [string]: PlayerDataTypes.Id } = {}
            for item, dropped in state.ground do
                lying[item] = dropped.id
            end
            return lying
        end,
    }
end

return createDrops
