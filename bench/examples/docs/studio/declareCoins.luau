-- Studio and testing page: the whole module a game's Script and its test in Lune both require.
--- page
-- src/server/declareCoins.luau
local Kura = require("../../../../src") -- shown: local Kura = require("../../roblox_packages/Kura")

type Coins = { balance: number }

return function(store: Kura.Store)
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): (Coins?, string?)
            if not (price > 0) or data.balance < price then
                return nil, "NotEnough"
            end
            data.balance -= price
            return data, nil
        end,
    })
    return { coins = coins, earn = earn, spend = spend }
end
