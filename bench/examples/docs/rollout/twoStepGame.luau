-- Deploying a format change page: an instance with the two-step rollout and its switches, and a
-- slice whose new build renames a field, with the way back.
local Kura = require("../../../../src")
local Switches = require("../../../../modules/switches")
local asTable = require("../../../../src/libraries/asTable")

return function(services: Kura.Services)
    --- page
    local store = Kura.createStore({
        services = services,
        storeName = "mygame",
        rollout = "twoStep",
    })
    -- Before any player is loaded: the switches say which pair of versions each slice is saved in.
    Switches.create(store)

    type Inventory = { coins: number }
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { coins = 0 },
        migrations = {
            -- 1: `gold` is called `coins`. `down` is the way back to version 0, the shape the
            -- build before this one reads: pure, given a copy, never yields.
            {
                up = function(old: unknown): unknown
                    local fields = asTable(old)
                    return { coins = if fields then fields.gold else 0 }
                end,
                down = function(new: unknown): unknown
                    local fields = asTable(new)
                    return { gold = if fields then fields.coins else 0 }
                end,
            },
        },
    })
    --- end
    return { store = store, inventory = inventory }
end
