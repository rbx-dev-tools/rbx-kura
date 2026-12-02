-- Getting started, step 3: the first script with an inventory and a shop that sells a sword for
-- coins, all or nothing. Its pieces are the lines the page shows as new.
local TutorialTypes = require("./TutorialTypes")

-- The Roblox globals are parameters, `any`: see `TutorialTypes.Script`.
return function(
    game: any,
    task: any,
    Instance: any,
    Enum: any,
    warn: (message: string) -> (),
    workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = library -- shown: local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    --- piece total
    coins.total("coins", function(data)
        return data.balance
    end)
    --- end piece

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    --- piece shop
    type Inventory = { items: { [string]: boolean } }
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
        end,
    })

    local addItem = inventory.operation({
        name = "Inventory.add",
        run = function(data, item: string): (Inventory?, string?)
            if data.items[item] then
                return nil, "AlreadyOwned"
            end
            data.items[item] = true
            return data, nil
        end,
    })
    --- end piece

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

    --- piece buy
    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = playerData.applyAll({
            playerData.step(player.UserId, spend, SWORD_PRICE),
            playerData.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        end
    end)
    --- end piece

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    --- end
end
