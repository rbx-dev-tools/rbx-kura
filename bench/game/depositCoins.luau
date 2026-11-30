-- The player puts coins into the world chest: debited in memory first, then written to the chest.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local updateChest = require("./updateChest")

local depositCoins: GameContextTypes.Action = function(context, slot, session)
    if session.data.coins < 1 or not session.isActive() then
        return
    end
    local amount = context.random.integer(1, math.min(session.data.coins, GameFormat.MAX_TRANSFER))
    local id = context.world.nextId("deposit")
    session.data.coins -= amount
    session.data.deposits[id] = amount
    session.data.rev += 1
    context.record(slot.userId, { kind = "depositCoins", id = id, amount = amount })
    local written = updateChest(context, function(chest)
        chest.deposits[id] = amount
    end)
    context.record(slot.userId, { kind = "depositEnd", id = id, result = if written then "written" else "unknown" })
end

return depositCoins
