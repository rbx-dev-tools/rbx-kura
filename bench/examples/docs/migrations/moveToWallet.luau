-- Migrations page: the coins leave the inventory of `secondStep` for a new slice, the wallet. The
-- inventory gains a third step that drops them, and the wallet's first step moves them in.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    type InventoryV0 = { gold: number?, items: { string } }
    type InventoryV1 = { coins: number?, items: { string } }

    --- page
    --- piece drop
    -- The format of version 2 of the inventory, as the build of its step 2 saved it.
    type InventoryV2 = { coins: number?, items: { [string]: boolean } }

    local inventorySteps: { Kura.Migration } = {
        -- 1 and 2: as before, unchanged.
        --- end piece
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
        --- piece drop
        -- 3: the coins went to the wallet (its step 1), which read them right after step 2.
        {
            label = "coinsMoved",
            up = function(old: InventoryV2)
                return { items = old.items }
            end,
        },
    }
    --- end piece

    type Inventory = { items: { [string]: boolean } }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { items = {} },
        migrations = inventorySteps,
    })

    --- piece wallet
    type Wallet = { coins: number }
    -- What the totals count: the inventory before or after its step 3, the wallet before or after
    -- the move, or nil for a slice the record does not hold.
    type Counted = { coins: number? }?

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
                move = function(old: Wallet?, sources: { inventory: InventoryV2? })
                    local held = if old then old.coins else 0
                    local moved = if sources.inventory then sources.inventory.coins or 0 else 0
                    return { coins = held + moved }
                end,
                -- Counted before and after the move: the load is refused if a coin is lost.
                totals = {
                    coins = function(slices: { inventory: Counted, wallet: Counted }): number
                        local items, held = slices.inventory, slices.wallet
                        return (if items then items.coins or 0 else 0) + (if held then held.coins or 0 else 0)
                    end,
                },
            },
        },
    })
    --- end piece
    --- end
    return { inventory = inventory, wallet = wallet }
end
