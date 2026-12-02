-- Home page and cheat sheet: the smallest complete game, a server Script. Players are loaded as
-- they join, their coins show on the leaderboard, they earn coins every minute, and the shop's
-- prompt spends them, refused when the player has too few. `smallestGame.spec` runs it on the
-- memory world (`createFakeRoblox`) and fails when its shown part grows past
-- `DocsFormat.SMALLEST_GAME_LINES` lines: the owner's measure of a library pleasant to use.
local TutorialTypes = require("../tutorial/TutorialTypes")

-- The Roblox globals are parameters, `any`, as for every script of the pages (`TutorialTypes`).
return function(
    game: any,
    task: any,
    Instance: any,
    _Enum: RobloxEnums,
    _warn: (message: string) -> (),
    workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local Players = game:GetService("Players")
    local Kura = library -- shown: local Kura = require(game.ServerStorage.Packages.Kura)

    local store = Kura.createStore({ storeName = "mygame" })
    local coins = store.slice({ key = "coins", default = 0 })
    local add = coins.operation({
        name = "Coins.add",
        run = function(balance, amount: number) -- nil refuses: nothing changes
            return if balance + amount >= 0 then balance + amount else nil, nil
        end,
    })

    Kura.bindPlayersAsync(store) -- loads each player who joins, saves when they leave
    coins.observe(function(userId, balance) -- each loaded player, then each change
        local player = Players:GetPlayerByUserId(userId)
        local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        stats.Name, stats.Parent = "leaderstats", player
        local shown = stats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name, shown.Value, shown.Parent = "Coins", balance, stats
    end)

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        store.apply(player.UserId, add, -50) -- refused while the player has less than 50
    end)
    while task.wait(60) do
        for _, player in Players:GetPlayers() do
            store.apply(player.UserId, add, 10)
        end
    end
    --- end
end
