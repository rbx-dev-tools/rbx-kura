-- Migrations page: a field added to the default of the coins, which needs no step, and the
-- operation of the previous build, which keeps the new field.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    type Coins = { balance: number, level: number }
    local coins = store.slice<<Coins>>({
        key = "coins",
        -- `level` is new in this build. A player saved before it gets `level = 1` at their next load.
        default = { balance = 0, level = 1 },
    })

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount -- changes what it received: `level` stays
            return data, nil
        end,
    })
    --- end
    return { coins = coins, earn = earn }
end
