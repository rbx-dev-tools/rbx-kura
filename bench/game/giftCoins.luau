-- The player gives coins to another player of the same server. Value leaves one profile and enters
-- another: with a library that has transactions the two changes go through it, otherwise they are
-- two changes in memory, each saved whenever its own profile is.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local sortedKeys = require("./sortedKeys")

local giftCoins: GameContextTypes.Action = function(context, slot, session)
    local library = context.library
    if library == nil or not session.isActive() or session.data.coins < 1 then
        return
    end
    local others: { GameContextTypes.Slot } = {}
    for _, userId in sortedKeys(context.slots) do
        local other = context.slots[userId]
        if other ~= slot and other.session ~= nil and other.session.isActive() then
            table.insert(others, other)
        end
    end
    if #others == 0 then
        return
    end
    local receiver = others[context.random.integer(1, #others)]
    local receiving = receiver.session
    if receiving == nil then
        return
    end
    local amount = context.random.integer(1, math.min(session.data.coins, GameFormat.MAX_TRANSFER))
    local id = context.world.nextId("gift")

    local function debit(data: GameTypes.GameData)
        data.coins -= amount
        data.sent[id] = amount
        data.rev += 1
    end
    local function credit(data: GameTypes.GameData)
        data.coins += amount
        data.received[id] = amount
        data.rev += 1
    end

    -- Recorded before the changes: a transaction yields, and the checker needs to know which
    -- commits came after the gift started.
    context.record(slot.userId, { kind = "gift", other = receiver.userId, id = id, amount = amount })
    if library.transact then
        local done = library.transact({
            { session = session, apply = debit },
            { session = receiving, apply = credit },
        })
        context.record(slot.userId, { kind = "giftEnd", id = id, result = if done then "done" else "abandoned" })
    else
        debit(session.data)
        credit(receiving.data)
    end
end

return giftCoins
