-- The player puts an item into the world chest. The item leaves the profile in memory first, then
-- the chest key is written: two keys, no transaction, which is all a game can do on its own.
local GameContextTypes = require("./GameContextTypes")
local sortedKeys = require("./sortedKeys")
local updateChest = require("./updateChest")

local depositItem: GameContextTypes.Action = function(context, slot, session)
    local held = sortedKeys(session.data.items)
    if #held == 0 or not session.isActive() then
        return
    end
    local id = held[context.random.integer(1, #held)]
    session.data.items[id] = nil
    session.data.rev += 1
    context.record(slot.userId, { kind = "depositItem", id = id })
    local written = updateChest(context, function(chest)
        chest.items[id] = true
    end)
    context.record(slot.userId, { kind = "depositEnd", id = id, result = if written then "written" else "unknown" })
end

return depositItem
