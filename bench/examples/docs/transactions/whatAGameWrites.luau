-- Transactions page: what a game writes, a sword sold for coins between two players.
local Kura = require("../../../../src")
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Swords = { [string]: boolean }
type Coins = { balance: number }

return function(store: Kura.Store, sellerId: number, buyerId: number, swordId: string): Kura.Pending<nil>
    local swords = store.slice<<Swords>>({ key = "swords", default = {} })
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local giveSword = swords.operation({
        name = "Swords.give",
        run = function(data, sword: { id: string }): (Swords?, string?)
            if not data[sword.id] then
                return nil, "NotOwned"
            end
            data[sword.id] = nil
            return data, nil
        end,
    })
    local receiveSword = swords.operation({
        name = "Swords.receive",
        run = function(data, sword: { id: string }): (Swords?, string?)
            data[sword.id] = true
            return data, nil
        end,
    })
    local payCoins = coins.operation({
        name = "Coins.pay",
        run = function(data, amount: number): (Coins?, string?)
            if data.balance < amount then
                return nil, "NotEnough"
            end
            data.balance -= amount
            return data, nil
        end,
    })
    local receiveCoins = coins.operation({
        name = "Coins.receive",
        run = function(data, amount: number): (Coins?, string?)
            data.balance += amount
            return data, nil
        end,
    })

    --- page
    local transactions = Transactions.create(store)

    local trade = transactions.transact({
        transactions.step(sellerId, giveSword, { id = swordId }),
        transactions.step(buyerId, receiveSword, { id = swordId }),
        transactions.step(buyerId, payCoins, 50),
        transactions.step(sellerId, receiveCoins, 50),
    })
    trade.settled(function(result)
        -- { ok = true }: every record holds the trade, durably
        -- { ok = false, reason = "Aborted" }: no record holds it, and none ever will
        -- { ok = false, reason = "Unresolved" }: the records cannot say yet
        print(result)
    end)
    --- end

    return trade
end
