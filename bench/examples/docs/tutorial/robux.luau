-- Getting started, step 4: the shop of step 3, and a developer product that sells coins for
-- Robux. Its pieces are the lines the page shows as new.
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
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = library -- shown: local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    --- piece receipts
    local receipts = PlayerData.createReceipts(playerData)
    --- end piece

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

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

    --- piece product
    local COINS_PRODUCT = 1234567890 -- the id of your developer product
    receipts.handle(COINS_PRODUCT, earn, function()
        return 500
    end)
    --- end piece

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    --- piece process
    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end
    --- end piece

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

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    --- end
end
