-- The player drops an item on the ground. With a library that has the capability `drops` the item
-- stays in the player's record, marked as dropped, until someone picks it up; otherwise it leaves
-- the profile and belongs to the memory of the server only, until someone picks it up.
local GameContextTypes = require("./GameContextTypes")
local sortedKeys = require("./sortedKeys")

local dropItem: GameContextTypes.Action = function(context, slot, session)
    local library = context.library
    local held = sortedKeys(session.read().items)
    if library == nil or #held == 0 or not session.isActive() then
        return
    end
    local id = held[context.random.integer(1, #held)]
    local drops = library.drops
    if drops ~= nil then
        if drops.drop(session, id) then
            context.record(slot.userId, { kind = "drop", id = id })
        end
        return
    end
    if not session.apply("takeItem", { id = id }) then
        return
    end
    table.insert(context.floor, id)
    context.record(slot.userId, { kind = "drop", id = id })
end

return dropItem
