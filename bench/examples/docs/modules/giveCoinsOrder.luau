-- Orders page: the smallest order, 100 coins given by support to a player who may be offline.
local Kura = require("../../../../src")
local Orders = require("../../../../modules/orders") -- shown: local Orders = require(game:GetService("ServerStorage").Packages.Orders)

type Coins = { balance: number }

return function(store: Kura.Store, coins: Kura.Slice<Coins>)
    --- page
    local orders = Orders.create(store) -- before any player is loaded, on every server

    local giveCoins = coins.operation({
        name = "Coins.give",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })

    -- From a support command, on any server. Yields. The player may be here, elsewhere, or offline.
    local function compensate(userId: number, ticket: string): Kura.Result<nil>
        return orders.applyAsync(userId, ticket, giveCoins, 100, { by = "support", note = "lost coins" })
    end
    --- end

    return { compensate = compensate }
end
