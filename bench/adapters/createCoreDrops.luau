-- The capability `drops` of the core's adapter: `Library.drops` through the dropped items module
-- (`src/modules/drops`, design 11.3), the way a game is meant to use it. A dropped item stays in
-- the dropper's record, moved from `items` to `ground` by `dropMark`, and listed in the zone of the
-- module with what gives it back (`dropRestore`); a pick-up is a transfer of the inbox from the
-- dropper to the picker, `takeDropped` then `addItem`, delivered once.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local GameTypes = require("../game/GameTypes")
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createDrops = require("../../src/modules/drops/createDrops")
local sortedKeys = require("../game/sortedKeys")

type CoreOperations = CoreAdapterTypes.CoreOperations

local function named(
    operations: CoreOperations,
    name: string
): PlayerDataTypes.Operation<GameTypes.OperationArgs, boolean>
    local operation = operations[name]
    if operation == nil then
        error(`the dropped items name the operation "{name}", which the game does not have`, 0)
    end
    return operation
end

local function createCoreDrops(
    playerData: PlayerDataTypes.PlayerData,
    inbox: InboxTypes.Inbox,
    operations: CoreOperations,
    userOf: (session: AdapterTypes.Session) -> number?
): AdapterTypes.Drops
    local drops = createDrops(playerData, inbox)
    local kind = drops.kind({
        name = CoreAdapterFormat.DROP_KIND,
        drop = named(operations, "dropMark"),
        restore = named(operations, "dropRestore"),
        transfer = inbox.transfer({
            name = CoreAdapterFormat.PICK_UP_TRANSFER,
            debit = named(operations, "takeDropped"),
            credit = named(operations, "addItem"),
            channel = CoreAdapterFormat.CHANNELS.pickUp,
        }),
    })

    return {
        drop = function(session: AdapterTypes.Session, item: string): boolean
            local userId = userOf(session)
            if userId == nil then
                return false
            end
            local args: GameTypes.OperationArgs = { id = item }
            return drops.drop(userId, kind, item, args).ok
        end,
        pickUp = function(session: AdapterTypes.Session, item: string): boolean
            local userId = userOf(session)
            if userId == nil then
                return false
            end
            -- Past the refusals, which settle it at once as failed with nothing changed.
            return drops.pickUp(userId, item).status() ~= "failed"
        end,
        onGround = function(): { string }
            return sortedKeys(drops.onGround())
        end,
    }
end

return createCoreDrops
