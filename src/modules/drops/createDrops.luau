-- Builds the dropped items on an instance of the core and its transfers module (requirement T1,
-- design 11.3): registers its plug-in and returns its API.
--
--   local drops = createDrops(host, inbox)
--   local swords = drops.kind({ name = "Bag.item", drop = markDropped, restore = unmark, transfer = handOver })
--   drops.drop(userId, swords, "sword-00f3", { id = "sword-00f3" })
--   local taken = drops.pickUp(otherUserId, "sword-00f3")
local DropFormat = require("./DropFormat")
local DropTypes = require("./DropTypes")
local InboxTypes = require("../inbox/InboxTypes")
local asTable = require("../../libraries/asTable")
local drop = require("./drop")
local kind = require("./kind")
local pickUp = require("./pickUp")
local returnDrops = require("./returnDrops")
local takeBack = require("./takeBack")

local function createDrops(host: InboxTypes.Host, inbox: InboxTypes.Inbox, config: DropTypes.Config?): DropTypes.Drops
    local state: DropTypes.State = {
        host = host,
        inbox = inbox,
        kinds = {},
        ground = {},
        returnSeconds = (config and config.returnSeconds) or DropFormat.DROP_RETURN_SECONDS,
    }

    host.register({
        name = "drops",
        zones = { DropFormat.ZONE_GROUND },
        -- An owner zone: the snapshot's, and no zone at all when nothing is on the ground.
        merge = function(_: string, _: unknown, memory: unknown, _: InboxTypes.SaveContext): unknown
            local ground = asTable(memory)
            if ground == nil or next(ground) == nil then
                return nil
            end
            return ground
        end,
        resolveOnLoad = function(session: InboxTypes.Session, _: { [string]: unknown }): boolean
            return returnDrops(state, session)
        end,
    })
    -- The ground of this server forgets what a session that ended had dropped: the record still
    -- lists it, and gives it back at its next load.
    host.ended(function(session: InboxTypes.Session)
        for item, dropped in state.ground do
            if dropped.session.sessionId == session.sessionId then
                state.ground[item] = nil
                dropped.cancel()
            end
        end
    end)

    return {
        kind = function(definition: DropTypes.KindDefinition): DropTypes.Kind
            return kind(state, definition)
        end,
        drop = function(
            id: InboxTypes.Id,
            declared: DropTypes.Kind,
            item: string,
            args: unknown
        ): InboxTypes.Result<nil>
            return drop(state, id, declared, item, args)
        end,
        pickUp = function(pickerId: InboxTypes.Id, item: string): InboxTypes.Pending<nil>
            return pickUp(state, pickerId, item)
        end,
        takeBack = function(item: string): InboxTypes.Result<nil>
            return takeBack(state, item)
        end,
        onGround = function(): { [string]: InboxTypes.Id }
            local lying: { [string]: InboxTypes.Id } = {}
            for item, dropped in state.ground do
                lying[item] = dropped.id
            end
            return lying
        end,
    }
end

return createDrops
