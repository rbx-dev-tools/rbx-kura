-- API reference page, declaring the data: a slice, its operations, a retired slice, the schema.
-- Each piece is shown under the heading of its call; the spec runs the whole file.
local Kura = require("../../../../src")

type Coins = { balance: number }

return function(store: Kura.Store)
    --- page
    --- piece slice
    local coins = store.slice<<Coins>>({
        key = "coins", -- its name in the saved data: never renamed
        default = { balance = 0 }, -- what a new player starts with
        valuables = {
            coins = function(data) -- what a player can buy, trade or lose
                return data.balance
            end,
        },
    })
    --- end piece
    --- piece operation
    local earn = coins.operation({
        name = "Coins.earn", -- unique in the game
        run = function(data, amount: number)
            data.balance += amount
            return data, nil -- the new value, and what `apply` answers
        end,
    })
    --- end piece
    --- piece action
    local claimDaily = coins.action({ -- applied as store.apply(userId, claimDaily)
        name = "Coins.claimDaily",
        run = function(data)
            data.balance += 100
            return data, nil
        end,
    })
    --- end piece
    --- piece retiredSlice
    store.retiredSlice({ key = "oldInventory" }) -- a move can still read it; the next save drops it
    --- end piece
    --- piece schema
    local schema = store.schema() -- coins = { serializer = 0, version = 0, switch = "schema.coins.serializer0.v0" }
    --- end piece
    --- end
    return { coins = coins, earn = earn, claimDaily = claimDaily, schema = schema }
end
