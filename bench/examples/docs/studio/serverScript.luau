-- Studio and testing page: the one script that touches the engine.
local declare = require("../recipes/coins")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global. The
-- library finds the engine itself.
return function(game: any)
    --- page
    local _storage = game -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = require("../../../../src") -- shown: local Kura = require(ServerStorage.Kura)
    local declareCoins = declare -- shown: local declareCoins = require(ServerStorage.Game.declareCoins)

    local store = Kura.createStore({ game = "mygame", dataVersion = 1 })
    declareCoins(store) -- every slice, operation and module, before any player is loaded

    Kura.bindPlayers(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })
    --- end
end
