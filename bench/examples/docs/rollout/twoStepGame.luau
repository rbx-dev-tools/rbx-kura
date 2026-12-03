-- Deploying a format change page: an instance with the two-step rollout, and a slice whose new
-- build renames a field, with the way back.
local Kura = require("../../../../src")

return function(services: Kura.Services, pairsOn: { [string]: boolean })
    --- page
    local store = Kura.createStore({ -- shown: local store = Kura.createStore({
        services = services, -- shown:     storeName = "mygame",
        storeName = "mygame", -- shown:     rollout = "twoStep",
        rollout = "twoStep", -- shown:     -- Whether a pair of versions is on, from your live settings. Never yields.
        rolloutSwitch = function(name: string): boolean? -- shown:     rolloutSwitch = function(name: string): boolean?
            return pairsOn[name] == true -- shown:         return pairsOn[name] == true
        end, -- shown:     end,
    }) -- shown: })

    -- The format of version 0, as the build before this one saved it.
    type InventoryV0 = { gold: number? }

    type Inventory = { coins: number }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { coins = 0 },
        migrations = {
            -- 1: `gold` is called `coins`. `down` is the way back to version 0, the shape the
            -- build before this one reads: pure, given a copy, never yields.
            {
                up = function(old: InventoryV0)
                    return { coins = old.gold or 0 }
                end,
                down = function(new: Inventory)
                    return { gold = new.coins }
                end,
            },
        },
    })
    --- end
    return { store = store, inventory = inventory }
end
