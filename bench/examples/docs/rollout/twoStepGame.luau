-- Deploying a format change page: an instance with the two-step rollout and its switches, and a
-- slice whose new build renames a field, with the way back.
local PlayerData = require("../../../../src")
local asTable = require("../../../../src/libraries/asTable")

return function(services: PlayerData.Services)
    --- page
    local isStudio = services.server.isStudio
    local environment: "studio" | "production" = if isStudio then "studio" else "production"
    local playerData = PlayerData.createPlayerData({
        services = services,
        game = "mygame",
        dataVersion = 1,
        rollout = "twoStep",
    })
    -- Before any player is loaded: the switches say which pair of versions each slice is saved in.
    local name =
        PlayerData.buildName({ game = "mygame", environment = environment, dataVersion = 1 }, "switches", nil, isStudio)
    PlayerData.createSwitches(playerData, {
        read = function(): unknown -- without the read cache
            return (services.dataStores.getFresh(name.store, "switches"))
        end,
        clock = services.clocks.clock,
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
    })

    type Inventory = { coins: number }
    local inventory = playerData.slice<<Inventory>>({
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
    return { playerData = playerData, inventory = inventory }
end
