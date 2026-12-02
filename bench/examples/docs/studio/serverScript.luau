-- Studio and testing page: the one script that touches the engine.
local declare = require("../recipes/coins")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global. The
-- library finds the engine itself.
return function(game: any)
    --- page
    local _storage = game -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require("../../../../src") -- shown: local PlayerData = require(ServerStorage.PlayerData)
    local declareCoins = declare -- shown: local declareCoins = require(ServerStorage.Game.declareCoins)

    local playerData = PlayerData.createPlayerData({ game = "mygame", dataVersion = 1 })
    declareCoins(playerData) -- every slice, operation and module, before any player is loaded

    PlayerData.bindPlayers(playerData, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })
    --- end
end
