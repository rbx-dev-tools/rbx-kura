-- Transfers page: the smallest gift, coins from one player to another who may be offline.
local Inbox = require("../../../../modules/inbox") -- shown: local Inbox = require(game:GetService("ServerStorage").Packages.Inbox)
local Kura = require("../../../../src")

type Coins = { balance: number }

return function(store: Kura.Store, coins: Kura.Slice<Coins>)
    --- page
    local inbox = Inbox.create(store) -- before any player is loaded

    -- Runs on the sender: refuses what they cannot give.
    local giveCoins = coins.operation({
        name = "Coins.give",
        run = function(data, amount: number): (Coins?, string?)
            if data.balance < amount then
                return nil, "NotEnough"
            end
            data.balance -= amount
            return data, nil
        end,
    })
    -- Runs on the receiver, now or at their next load: never refuses.
    local receiveCoins = coins.operation({
        name = "Coins.receive",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local coinGift = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })

    -- Never yields. The receiver may be on this server, on another one, or offline.
    local function giveTo(fromId: number, toId: number, amount: number): Kura.Pending<nil>
        return inbox.send(fromId, toId, coinGift, amount)
    end
    --- end

    return { inbox = inbox, giveTo = giveTo, receiveCoins = receiveCoins }
end
