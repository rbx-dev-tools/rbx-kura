-- The player drops an item on the ground. The item leaves the profile and now belongs to the
-- memory of the server only, until someone picks it up.
local GameContextTypes = require("./GameContextTypes")
local sortedKeys = require("./sortedKeys")

local dropItem: GameContextTypes.Action = function(context, slot, session)
    local held = sortedKeys(session.read().items)
    if #held == 0 or not session.isActive() then
        return
    end
    local id = held[context.random.integer(1, #held)]
    if not session.apply("takeItem", { id = id }) then
        return
    end
    table.insert(context.floor, id)
    context.record(slot.userId, { kind = "drop", id = id })
end

return dropItem
