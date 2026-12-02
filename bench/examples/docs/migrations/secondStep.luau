-- Migrations page: the slice of `renameField`, one build later, with a second step appended.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    -- The format of version 0, as the build before any step saved it.
    type InventoryV0 = { gold: number?, items: { string } }
    -- The format of version 1, as the build of step 1 saved it.
    type InventoryV1 = { coins: number?, items: { string } }

    -- The list is declared with its type: its steps take different types (see below).
    local inventorySteps: { Kura.Migration } = {
        -- 1: the field `gold` is called `coins` from this build on.
        {
            label = "goldIsCoins",
            up = function(old: InventoryV0)
                return { coins = old.gold, items = old.items }
            end,
        },
        -- 2: the items were a list of names; they are a set, name -> true.
        {
            label = "itemsAsSet",
            up = function(old: InventoryV1)
                local set: { [string]: boolean } = {}
                for _, name in old.items do
                    set[name] = true
                end
                return { coins = old.coins, items = set }
            end,
        },
    }

    type Inventory = { coins: number, items: { [string]: boolean } }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { coins = 0, items = {} },
        migrations = inventorySteps,
    })
    --- end
    return inventory
end
