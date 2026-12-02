-- Recipes page, the setup every recipe starts from: a slice of coins that are value, an
-- operation that earns and one that spends.
local Kura = require("../../../../src")

--- page
type Coins = { balance: number }

local function declareCoins(store: Kura.Store)
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        studio = { balance = 10000 },
        -- Coins are value: lowering them is a move of value, which an operation does.
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        category = "Gameplay",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    -- An operation that can refuse states its results: nil refuses, the second value says why.
    local spend = coins.operation({
        name = "Coins.spend",
        category = "Shop",
        run = function(data, amount: number): (Coins?, number)
            if amount <= 0 or data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })
    return { coins = coins, earn = earn, spend = spend }
end
--- end

return declareCoins
