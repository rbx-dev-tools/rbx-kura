-- The player buys an item from another player of the same server: coins one way, a unique item
-- the other, which must happen whole or not at all. With a library that has transactions the four
-- steps go through one; otherwise they are four changes in memory, each profile saved whenever it
-- is. The item is the seller's first one, so two buyers at the same instant want the same item.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local SimTypes = require("../sim/SimTypes")
local pickPartner = require("./pickPartner")
local sortedKeys = require("./sortedKeys")

local tradeItem: GameContextTypes.Action = function(context, slot, session, args)
    local library = context.library
    local coins = session.read().coins
    if library == nil or not session.isActive() or coins < 1 then
        return
    end
    local seller = pickPartner(context, slot, args)
    local selling = if seller then seller.session else nil
    if seller == nil or selling == nil then
        return
    end
    local item = sortedKeys(selling.read().items)[1]
    if item == nil then
        return
    end
    local price = context.random.integer(1, math.min(coins, GameFormat.MAX_TRANSFER))
    local id = context.world.nextId("trade")
    local payment: GameTypes.OperationArgs = { id = id, amount = price }
    local steps: { AdapterTypes.Step } = {
        { session = session, operation = "giftDebit", args = payment },
        { session = selling, operation = "giftCredit", args = payment },
        { session = selling, operation = "takeItem", args = { id = item } },
        { session = session, operation = "addItem", args = { id = item } },
    }
    local event: SimTypes.EventFields = { kind = "trade", other = seller.userId, id = id, amount = price, key = item }

    if library.transact then
        -- Recorded before the changes: a transaction yields.
        context.record(slot.userId, event)
        local done = library.transact(steps)
        context.record(slot.userId, {
            kind = "tradeEnd",
            id = id,
            result = if done then "done" else "abandoned",
            detail = "trades",
        })
        return
    end
    for index, step in steps do
        if not step.session.apply(step.operation, step.args) then
            return
        end
        if index == 1 then
            context.record(slot.userId, event)
        end
    end
end

return tradeItem
