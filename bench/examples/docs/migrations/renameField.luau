-- Migrations page: a field renamed by a first step.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    -- The format of version 0, as the previous build saved it.
    type InventoryV0 = { gold: number?, items: { string } }

    type Inventory = { coins: number, items: { string } }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { coins = 0, items = {} },
        migrations = {
            -- 1: the field `gold` is called `coins` from this build on.
            {
                label = "goldIsCoins",
                up = function(old: InventoryV0)
                    return { coins = old.gold, items = old.items }
                end,
            },
        },
    })
    --- end
    return inventory
end
