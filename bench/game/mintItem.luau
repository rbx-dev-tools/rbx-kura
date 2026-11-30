-- The player finds a unique item. Ids are never reused.
local GameContextTypes = require("./GameContextTypes")

local mintItem: GameContextTypes.Action = function(context, slot, session)
    local id = context.world.nextId("item")
    if session.apply("mint", { id = id }) then
        context.record(slot.userId, { kind = "mint", id = id })
    end
end

return mintItem
