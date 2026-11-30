-- The player earns coins, and sometimes finds a unique item. Value comes in: nothing to guard.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")

local earn: GameContextTypes.Action = function(context, slot, session)
    local data = session.data
    data.earned += 1
    data.coins += GameFormat.EARN_COINS
    data.rev += 1
    context.record(slot.userId, { kind = "earn", amount = data.earned })
    if context.random.chance(GameFormat.MINT_CHANCE) then
        local id = context.world.nextId("item")
        data.items[id] = true
        data.rev += 1
        context.record(slot.userId, { kind = "mint", id = id })
    end
end

return earn
