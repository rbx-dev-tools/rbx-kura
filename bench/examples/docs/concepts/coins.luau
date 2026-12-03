-- Slices and operations page: a slice and its default, an operation that answers a result, an
-- operation that refuses, and what each call answers. The spec checks every answer the page shows.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, player: DocsTypes.Player)
    --- page
    --- piece slice
    -- One part of every player's data: a new player starts with the default.
    local coins = store.slice({ key = "coins", default = { balance = 0 } })
    --- end piece
    --- end
    store.loadAsync(player.UserId)
    --- page
    --- piece slice

    local current = store.read(player.UserId, coins) -- { balance = 0 }, or nil before the player is loaded
    --- end piece
    --- piece operation
    local earn = coins.operation({
        name = "Coins.earn", -- unique in the game: "Feature.verb"
        run = function(data, amount: number)
            data.balance += amount -- change the table you received
            return data, nil -- the new data, then a result for the caller (here none)
        end,
    })

    local earned = store.apply(player.UserId, earn, 25)
    -- earned = { ok = true, data = { balance = 25 } }
    --- end piece
    --- piece refusal
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough" -- nil: nothing changes, and the caller is told why
            end
            data.balance -= price
            return data, nil
        end,
    })

    local spent = store.apply(player.UserId, spend, 100)
    -- spent = { ok = false, reason = "Refused", detail = "NotEnough" }
    --- end piece
    --- end
    return { coins = coins, data = current, earned = earned, spent = spent, spend = spend }
end
