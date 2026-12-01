-- Trades page: a sword sold for coins, all or nothing.

--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } }

-- `decisions` is the store of the next section; the call below gives it its type.
return function(playerData: PlayerData.PlayerData, decisions)
    -- Before any player is loaded. Note the argument: the host of the instance.
    local transactions = PlayerData.createTransactions(playerData.host, { decisions = decisions })

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)
    local swords = playerData.slice({ key = "swords", default = { owned = {} :: { [string]: boolean } } })
    swords.uniques(function(data)
        return data.owned
    end)

    local pay = coins.operation({
        name = "Coins.pay",
        category = "Shop",
        run = function(data, price: number): (Coins?, string?)
            if price <= 0 or data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
        end,
    })
    local earn = coins.operation({
        name = "Coins.earn",
        category = "Shop",
        run = function(data, price: number)
            return { balance = data.balance + price }, nil
        end,
    })
    local giveSword = swords.operation({
        name = "Swords.give",
        run = function(data, sword: { id: string }): (Swords?, string?)
            if not data.owned[sword.id] then
                return nil, "NotOwned"
            end
            data.owned[sword.id] = nil
            return data, nil
        end,
    })
    local takeSword = swords.operation({
        name = "Swords.take",
        run = function(data, sword: { id: string })
            data.owned[sword.id] = true
            return data, nil
        end,
    })

    -- Both players are on this server. Never yields.
    local function sell(sellerId: number, buyerId: number, swordId: string, price: number): PlayerData.Pending<nil>
        local trade = transactions.transact({
            transactions.step(sellerId, giveSword, { id = swordId }),
            transactions.step(buyerId, takeSword, { id = swordId }),
            transactions.step(buyerId, pay, price),
            transactions.step(sellerId, earn, price),
        })
        trade.settled(function(result)
            if result.ok then
                print(`trade {trade.id}: done`)
            elseif trade.status() == "failed" then
                print(`trade {trade.id}: nothing changed ({result.reason})`)
            else
                -- "unresolved": ask `transactions.outcome` later, never undo it yourself.
                print(`trade {trade.id}: not known yet`)
            end
        end)
        return trade
    end

    return { transactions = transactions, sell = sell, coins = coins, swords = swords, earn = earn, take = takeSword }
end
