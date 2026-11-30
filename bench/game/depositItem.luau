-- The player puts an item into a world chest. With a library that has transfers the deposit is
-- sent through it; otherwise the item leaves the profile in memory first and the chest key is
-- then written by hand: two keys, no transaction, which is all a game can do on its own.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local sortedKeys = require("./sortedKeys")
local updateChest = require("./updateChest")

local depositItem: GameContextTypes.Action = function(context, slot, session)
    local library = context.library
    local held = sortedKeys(session.read().items)
    if library == nil or #held == 0 or not session.isActive() then
        return
    end
    local id = held[context.random.integer(1, #held)]

    if library.send then
        local chest = GameFormat.CHEST_KEY_PREFIX .. context.random.integer(1, GameFormat.CHEST_COUNT)
        local accepted = library.send(session, { world = chest }, "depositItem", { id = id })
        context.record(slot.userId, {
            kind = if accepted then "depositItem" else "refused",
            id = id,
            result = "sent",
            detail = "deposits",
        })
        return
    end
    if not session.apply("takeItem", { id = id }) then
        return
    end
    context.record(slot.userId, { kind = "depositItem", id = id })
    local written = updateChest(context, function(chest)
        chest.items[id] = true
    end)
    context.record(slot.userId, { kind = "depositEnd", id = id, result = if written then "written" else "unknown" })
end

return depositItem
