-- Audit and switches page: the switches of a game.

--- page
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Switches = require("../../../../modules/switches") -- shown: local Switches = require(game:GetService("ServerStorage").Packages.Switches)

return function(store: Kura.Store)
    -- Before any player is loaded.
    local switches = Switches.create(store, {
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
