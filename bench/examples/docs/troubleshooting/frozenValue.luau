-- Troubleshooting page: changing a value that was read.
local Kura = require("../../../../src")

--- page
return function(coins: Kura.Slice<{ balance: number }>, userId: number)
    -- Not `held.balance += 10` on what `store.read` gave: ask the slice for the change.
    coins.update(userId, function(data)
        data.balance += 10 -- `data` is a private copy
        return data
    end)
end
