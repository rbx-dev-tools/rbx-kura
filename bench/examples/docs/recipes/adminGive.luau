-- Recipes page: an admin gives coins to a player who may be here, on another server, or offline.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<{ balance: number }>)
    coins.operation({
        name = "Admin.giveCoins", -- named, so the order names it and the audit shows it
        category = "Admin",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local orders = PlayerData.createOrders(playerData) -- before the first load
    -- Yields. Check who asks before calling it. The ticket id makes a retry safe.
    return function(userId: number, amount: number, ticket: string): string
        local request: PlayerData.OrderRequest =
            { kind = "apply", by = "support", operation = "Admin.giveCoins", args = amount }
        local placed = orders.place(userId, request, ticket)
        if not placed.ok then
            -- "Duplicate": this ticket is in the record already, from an earlier try.
            if placed.reason ~= "Duplicate" then
                return `Not given: {placed.reason}. Try again with the same ticket.`
            end
        end
        return "Given: at the player's next load, or their server's next save."
    end
end
