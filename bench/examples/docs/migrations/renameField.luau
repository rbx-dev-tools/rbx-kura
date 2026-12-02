-- Migrations page: a field renamed by a first step.
local Kura = require("../../../../src")
local fieldsOf = require("./fieldsOf")

return function(store: Kura.Store)
    --- page
    type Inventory = { coins: number, items: { string } }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { coins = 0, items = {} },
        migrations = {
            -- 1: the field `gold` is called `coins` from this build on.
            {
                label = "goldIsCoins",
                up = function(old: unknown): unknown
                    local fields = fieldsOf(old)
                    fields.coins, fields.gold = fields.gold, nil
                    return fields
                end,
            },
        },
    })
    --- end
    return inventory
end
