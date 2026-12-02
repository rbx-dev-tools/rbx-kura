-- Getting started, step 2: the first script, a server Script that saves coins, gives some every
-- minute and shows them on the leaderboard. Its spec runs it on the memory world, through a fake
-- of the few Roblox globals it touches (`createFakeRoblox`).
local TutorialTypes = require("./TutorialTypes")

-- The Roblox globals are parameters, `any`: the standard platform the analysis runs on knows no
-- Roblox global. `library` is the library itself, which the spec points at the memory world where
-- the real one would find the Roblox engine (`createFakeRoblox`).
return function(
    game: any,
    task: any,
    Instance: any,
    Enum: RobloxEnums,
    warn: (message: string) -> (),
    _workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local Players = game:GetService("Players")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = library -- shown: local Kura = require(ServerStorage.Packages.Kura)

    local store = Kura.createStore({ storeName = "mygame" })

    local coins = store.slice({ key = "coins", default = { balance = 0 } })

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    Kura.bindPlayersAsync(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    -- Each loaded player gets leaderstats, kept up to date, removed when their session ends.
    store.observe(function(id)
        local player = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
        if player == nil then
            return nil
        end
        local leaderstats = Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        local shown = Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Parent = leaderstats
        leaderstats.Parent = player
        local stop = coins.observe(function(changedId, data)
            if changedId == id then
                shown.Value = data.balance
            end
        end)
        return function()
            stop()
            leaderstats:Destroy()
        end
    end)

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            store.apply(player.UserId, earn, 10)
        end
    end
    --- end
end
