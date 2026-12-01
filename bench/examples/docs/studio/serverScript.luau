-- Studio and testing page: the one script that touches the engine.
local declare = require("../recipes/coins")

-- `game`, `task` and `Instance` are `any` here: the standard platform the analysis runs on knows
-- no Roblox global, nor `warn`.
return function(game: any, task: any, Instance: any, warn: (message: string) -> ())
    --- page
    local _storage = game -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require("../../../../src") -- shown: local PlayerData = require(ServerStorage.PlayerData)
    local declareCoins = declare -- shown: local declareCoins = require(ServerStorage.Game.declareCoins)

    local services = PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    declareCoins(playerData) -- every slice, operation and module, before any player is loaded

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })
    --- end
end
