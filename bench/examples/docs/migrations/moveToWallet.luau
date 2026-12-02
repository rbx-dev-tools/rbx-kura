-- Migrations page: the coins leave the inventory of `secondStep` for a new slice, the wallet. The
-- inventory gains a third step that drops them, and the wallet's first step moves them in.
local Kura = require("../../../../src")
local fieldsOf = require("./fieldsOf")

return function(store: Kura.Store)
    --- page
    type Inventory = { items: { [string]: boolean } }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { items = {} },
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
            --- piece drop
            -- 3: the coins went to the wallet (its step 1), which read them right after step 2.
            {
                label = "coinsMoved",
                up = function(old: unknown): unknown
                    local fields = fieldsOf(old)
                    fields.coins = nil
                    return fields
                end,
            },
            --- end piece
        },
    })

    --- piece wallet
    local function coinsIn(value: unknown): number
        local coins = fieldsOf(value).coins
        return if type(coins) == "number" then coins else 0
    end

    type Wallet = { coins: number }
    local wallet = store.slice<<Wallet>>({
        key = "wallet",
        default = { coins = 0 },
        valuables = {
            coins = function(data)
                return data.coins
            end,
        },
        migrations = {
            -- 1: the coins of the inventory, as they stand after its step "itemsAsSet".
            {
                reads = { inventory = "itemsAsSet" },
                move = function(old: unknown, sources: { [string]: unknown }): unknown
                    return { coins = coinsIn(old) + coinsIn(sources.inventory) }
                end,
                -- Counted before and after the move: the load is refused if a coin is lost.
                totals = {
                    coins = function(slices: { [string]: unknown }): number
                        return coinsIn(slices.inventory) + coinsIn(slices.wallet)
                    end,
                },
            },
        },
    })
    --- end piece
    --- end
    return { inventory = inventory, wallet = wallet }
end
