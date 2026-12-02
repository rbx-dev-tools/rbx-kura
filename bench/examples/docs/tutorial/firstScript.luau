-- Getting started, step 2: the first script, a server Script that saves coins, gives some every
-- minute and shows them on the leaderboard. Its spec runs it on the memory world, through a fake
-- of the few Roblox globals it touches (`createFakeRoblox`).
local TutorialTypes = require("./TutorialTypes")

-- The Roblox globals are parameters, `any`: the standard platform the analysis runs on knows no
-- Roblox global. `library` is the library itself, whose `createRobloxServices` the spec replaces.
return function(
    game: any,
    task: any,
    Instance: any,
    Enum: any,
    warn: (message: string) -> (),
    _workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local Players = game:GetService("Players")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = library -- shown: local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    coins.observe(function(userId, data)
        local player = Players:GetPlayerByUserId(userId)
        if player == nil then
            return
        end
        local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player
        local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Value = data.balance
        shown.Parent = leaderstats
    end)

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    --- end
end
