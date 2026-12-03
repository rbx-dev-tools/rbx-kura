-- Recipes page: coins from one player to another, who may be on another server or offline.
local Inbox = require("../../../../modules/inbox")
local Kura = require("../../../../src")

--- page
-- Call it before any player is loaded.
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>)
    local inbox = Inbox.create(store)
    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, nil)
            local left = data.balance - gift.amount
            return if gift.amount > 0 and left >= 0 then { balance = left } else nil, nil
        end,
    })
    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            data.balance += gift.amount
            return data, nil
        end,
    })
    local coinGift = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })

    return function(fromId: number, toId: number, amount: number, tell: (message: string) -> ())
        local sent = inbox.send(fromId, toId, coinGift, { amount = amount }) -- never yields
        sent.settled(function(result)
            -- "unresolved": the coins have left and will arrive later. Never give them back.
            local unsent = if sent.status() == "unresolved" then "On its way." else "Not sent."
            tell(if result.ok then "Delivered." else unsent)
        end)
    end
end
