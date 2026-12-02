-- Recipes page: an admin gives coins to a player who may be here, on another server, or offline.
local Kura = require("../../../../src")
local Orders = require("../../../../modules/orders")

--- page
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>)
    local giveCoins = coins.operation({
        name = "Admin.giveCoins", -- named, so the order names it and the audit shows it
        category = "Admin",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local orders = Orders.create(store) -- before the first load
    -- Yields. Check who asks before calling it. The ticket id makes a retry safe.
    return function(userId: number, amount: number, ticket: string): string
        local placed = orders.applyAsync(userId, ticket, giveCoins, amount, { by = "support" })
        if not placed.ok then
            -- "Duplicate": this ticket is in the record already, from an earlier try.
            if placed.reason ~= "Duplicate" then
                return `Not given: {placed.reason}. Try again with the same ticket.`
            end
        end
        return "Given: at the player's next load, or their server's next save."
    end
end
