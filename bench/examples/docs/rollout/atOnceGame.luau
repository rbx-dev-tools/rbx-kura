-- Deploying a format change page: the default rollout. The new build renames a field with one
-- migration step, and writes the new format from its first save.
local Kura = require("../../../../src")

return function(services: Kura.Services)
    --- page
    -- Build 2. Nothing to turn on: `rollout = "atOnce"` is the default.
    local store = Kura.createStore({ services = services, storeName = "mygame" }) -- shown: local store = Kura.createStore({ storeName = "mygame" })

    -- The format of version 0, as build 1 saved it.
    type InventoryV0 = { gold: number? }

    type Inventory = { coins: number }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { coins = 0 },
        migrations = {
            -- 1: `gold` is called `coins` from build 2 on.
            {
                up = function(old: InventoryV0)
                    return { coins = old.gold or 0 }
                end,
            },
        },
    })
    --- end
    return { store = store, inventory = inventory }
end
