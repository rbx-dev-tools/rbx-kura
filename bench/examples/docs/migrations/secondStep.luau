-- Migrations page: the slice of `renameField`, one build later, with a second step appended.
local Kura = require("../../../../src")
local fieldsOf = require("./fieldsOf")

return function(store: Kura.Store)
    --- page
    type Inventory = { coins: number, items: { [string]: boolean } }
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
            --- piece step
            -- 2: the items were a list of names; they are a set, name -> true.
            {
                label = "itemsAsSet",
                up = function(old: unknown): unknown
                    local fields = fieldsOf(old)
                    local set: { [string]: boolean } = {}
                    for _, name in fieldsOf(fields.items) do
                        if type(name) == "string" then
                            set[name] = true
                        end
                    end
                    fields.items = set
                    return fields
                end,
            },
            --- end piece
        },
    })
    --- end
    return inventory
end
