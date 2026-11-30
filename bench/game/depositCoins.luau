-- The player puts coins into a world chest. With a library that has transfers the deposit is sent
-- through it; otherwise the profile is debited in memory first and the chest key is then written
-- by hand: two keys, no transaction, which is all a game can do on its own.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local updateChest = require("./updateChest")

local depositCoins: GameContextTypes.Action = function(context, slot, session, args)
    local library = context.library
    local coins = session.read().coins
    if library == nil or coins < 1 or not session.isActive() then
        return
    end
    local amount = if args and args.amount
        then math.min(args.amount, coins)
        else context.random.integer(1, math.min(coins, GameFormat.MAX_TRANSFER))
    local id = context.world.nextId("deposit")
    local change: GameTypes.OperationArgs = { id = id, amount = amount }

    if library.send then
        local chest = GameFormat.CHEST_KEY_PREFIX .. context.random.integer(1, GameFormat.CHEST_COUNT)
        local accepted = library.send(session, { world = chest }, "depositCoins", change)
        context.record(slot.userId, {
            kind = if accepted then "depositCoins" else "refused",
            id = id,
            amount = amount,
            result = "sent",
            detail = "deposits",
        })
        return
    end
    if not session.apply("depositDebit", change) then
        return
    end
    context.record(slot.userId, { kind = "depositCoins", id = id, amount = amount })
    local written = updateChest(context, function(chest)
        chest.deposits[id] = amount
    end)
    context.record(slot.userId, { kind = "depositEnd", id = id, result = if written then "written" else "unknown" })
end

return depositCoins
