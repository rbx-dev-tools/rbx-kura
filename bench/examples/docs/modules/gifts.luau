-- Transfers page: gifts of coins and of a unique item.

--- page
local Inbox = require("../../../../modules/inbox") -- shown: local Inbox = require(game:GetService("ServerStorage").Packages.Inbox)
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } } -- sword id -> true

return function(store: Kura.Store)
    local inbox = Inbox.create(store) -- before any player is loaded

    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    -- The debit lowers the sender. It refuses what the sender cannot give.
    local giveCoins = coins.operation({
        name = "Coins.give",
        category = "Gift",
        run = function(data, gift: { amount: number }): (Coins?, string?)
            if gift.amount % 1 ~= 0 or gift.amount <= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - gift.amount }, nil
        end,
    })
    -- The credit raises the receiver by exactly what the debit took, and never refuses a gift that
    -- was already taken from the sender.
    local receiveCoins = coins.operation({
        name = "Coins.receive",
        category = "Gift",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })
    local coinGift = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })

    -- Items that exist once: the library follows each id from one record to the other.
    local swords = store.slice<<Swords>>({
        key = "swords",
        default = { owned = {} },
        valuables = {
            swords = function(data)
                return data.owned
            end,
        },
    })
    local giveSword = swords.operation({
        name = "Swords.give",
        category = "Gift",
        run = function(data, gift: { id: string }): (Swords?, string?)
            if not data.owned[gift.id] then
                return nil, "NotOwned"
            end
            data.owned[gift.id] = nil
            return data, nil
        end,
    })
    local receiveSword = swords.operation({
        name = "Swords.receive",
        category = "Gift",
        run = function(data, gift: { id: string })
            data.owned[gift.id] = true
            return data, nil
        end,
    })
    local swordGift = inbox.transfer({ name = "Swords.gift", debit = giveSword, credit = receiveSword })

    -- Never yields. The same arguments go to the debit and to the credit.
    local function sendCoins(fromId: number, toId: number, amount: number): Kura.Reason?
        local sent = inbox.send(fromId, toId, coinGift, { amount = amount })
        local answer = sent.result()
        if sent.status() == "failed" and answer ~= nil and not answer.ok then
            return answer.reason -- refused before the debit: nothing changed
        end
        -- From here the coins have left the sender. They reach the receiver, now or later.
        sent.settled(function(result)
            if result.ok then
                print(`the gift of {fromId} reached {toId}`)
            end
        end)
        return nil
    end

    local function sendSword(fromId: number, toId: number, swordId: string): Kura.Pending<nil>
        return inbox.send(fromId, toId, swordGift, { id = swordId })
    end

    return {
        inbox = inbox,
        coins = coins,
        swords = swords,
        receiveCoins = receiveCoins,
        receiveSword = receiveSword,
        sendCoins = sendCoins,
        sendSword = sendSword,
    }
end
