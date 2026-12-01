-- The player picks up an item lying on the ground of the server: through the library when it has
-- the capability `drops` (the first item it lists, which may be the player's own), otherwise the
-- oldest item of the memory of the server.
local GameContextTypes = require("./GameContextTypes")

local pickUpItem: GameContextTypes.Action = function(context, slot, session)
    local library = context.library
    if library == nil or not session.isActive() then
        return
    end
    local drops = library.drops
    if drops ~= nil then
        local item = drops.onGround()[1]
        if item ~= nil and drops.pickUp(session, item) then
            context.record(slot.userId, { kind = "pickUp", id = item })
        end
        return
    end
    local id = context.floor[1]
    if id == nil then
        return
    end
    if not session.apply("addItem", { id = id }) then
        return
    end
    table.remove(context.floor, 1)
    context.record(slot.userId, { kind = "pickUp", id = id })
end

return pickUpItem
