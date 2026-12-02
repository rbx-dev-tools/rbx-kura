-- Trades page: a sword sold for coins, all or nothing.

--- page
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } }

return function(store: Kura.Store)
    -- Before any player is loaded. The decisions go to the built-in store.
    local transactions = Transactions.create(store)

    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local swords = store.slice<<Swords>>({
        key = "swords",
        default = { owned = {} },
        valuables = {
            swords = function(data)
                return data.owned
            end,
        },
    })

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
    local function sell(sellerId: number, buyerId: number, swordId: string, price: number): Kura.Pending<nil>
        -- Each step is checked against its operation: `pay` takes a number, `giveSword` a table.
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
                -- "unresolved": ask `transactions.outcomeAsync` later, never undo it yourself.
                print(`trade {trade.id}: not known yet`)
            end
        end)
        return trade
    end

    return {
        transactions = transactions,
        sell = sell,
        coins = coins,
        swords = swords,
        pay = pay,
        earn = earn,
        give = giveSword,
        take = takeSword,
    }
end
