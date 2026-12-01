-- Audit and switches page: the switches of a game.

--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

return function(playerData: PlayerData.PlayerData, services: PlayerData.Services)
    local isStudio = services.server.isStudio
    local environment: "studio" | "production" = if isStudio then "studio" else "production"
    local name =
        PlayerData.buildName({ game = "mygame", environment = environment, dataVersion = 1 }, "switches", nil, isStudio)
    -- Before any player is loaded.
    local switches = PlayerData.createSwitches(playerData, {
        read = function(): unknown -- without the read cache
            return (services.dataStores.getFresh(name.store, "switches"))
        end,
        clock = services.clocks.clock,
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
    }, {
        -- What a switch is while the key does not name it. A channel left out is closed: name
        -- the channel of every module you use.
        defaults = { shop = true, gifts = true, trades = true, doubleCoins = false },
    })
    switches.onChanged(function(switch, on)
        print(`switch {switch}: {on}`)
    end)
    -- A switch of your own, read where the feature is: never yields.
    local function coinsPerRound(): number
        return if switches.get("doubleCoins") then 20 else 10
    end
    return { switches = switches, coinsPerRound = coinsPerRound }
end
