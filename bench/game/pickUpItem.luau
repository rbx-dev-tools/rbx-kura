-- The player picks up the oldest item lying on the ground of the server.
local GameContextTypes = require("./GameContextTypes")

local pickUpItem: GameContextTypes.Action = function(context, slot, session)
    if #context.floor == 0 or not session.isActive() then
        return
    end
    local id = table.remove(context.floor, 1)
    if id == nil then
        return
    end
    session.data.items[id] = true
    session.data.rev += 1
    context.record(slot.userId, { kind = "pickUp", id = id })
end

return pickUpItem
