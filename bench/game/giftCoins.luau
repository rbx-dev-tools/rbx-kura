-- The player gives coins to another player. Value leaves one profile and enters another. With a
-- library that has transfers the gift is sent through it, and the other player may be anywhere;
-- with one that only has transactions the two changes go through a transaction; otherwise they are
-- two changes in memory on the same server, each saved whenever its own profile is.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local pickPartner = require("./pickPartner")

local giftCoins: GameContextTypes.Action = function(context, slot, session, args)
    local library = context.library
    local coins = session.read().coins
    if library == nil or not session.isActive() or coins < 1 then
        return
    end
    local receiver = pickPartner(context, slot, args)
    local send = library.send
    -- Only a transfer reaches a player who is not on this server.
    local target = if receiver then receiver.userId elseif send and args then args.other else nil
    if target == nil then
        return
    end
    local amount = if args and args.amount
        then math.min(args.amount, coins)
        else context.random.integer(1, math.min(coins, GameFormat.MAX_TRANSFER))
    local id = context.world.nextId("gift")
    local change: GameTypes.OperationArgs = { id = id, amount = amount }

    if send ~= nil then
        local accepted = send(session, { userId = target }, "gift", change)
        context.record(slot.userId, {
            kind = if accepted then "gift" else "refused",
            other = target,
            id = id,
            amount = amount,
            result = "sent",
            detail = "gifts",
        })
        return
    end
    local receiving = if receiver then receiver.session else nil
    if receiving == nil then
        return
    end
    if library.transact then
        -- Recorded before the changes: a transaction yields.
        context.record(slot.userId, { kind = "gift", other = target, id = id, amount = amount })
        local done = library.transact({
            { session = session, operation = "giftDebit", args = change },
            { session = receiving, operation = "giftCredit", args = change },
        })
        context.record(slot.userId, {
            kind = "giftEnd",
            id = id,
            result = if done then "done" else "abandoned",
            detail = "gifts",
        })
    elseif session.apply("giftDebit", change) then
        context.record(slot.userId, { kind = "gift", other = target, id = id, amount = amount })
        receiving.apply("giftCredit", change)
    end
end

return giftCoins
