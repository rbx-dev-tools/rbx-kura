-- The player picks up the oldest item lying on the ground of the server.
local GameContextTypes = require("./GameContextTypes")

local pickUpItem: GameContextTypes.Action = function(context, slot, session)
    local id = context.floor[1]
    if id == nil or not session.isActive() then
        return
    end
    if not session.apply("addItem", { id = id }) then
        return
    end
    table.remove(context.floor, 1)
    context.record(slot.userId, { kind = "pickUp", id = id })
end

return pickUpItem
