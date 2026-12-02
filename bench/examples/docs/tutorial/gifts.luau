-- Getting started, step 5: the game of step 4, and a gift of coins to another player, online or
-- offline. Its pieces are the lines the page shows as new.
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
    local receipts = PlayerData.createReceipts(playerData)
    --- piece inbox
    local inbox = PlayerData.createInbox(playerData)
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

    local COINS_PRODUCT = 1234567890 -- the id of your developer product
    receipts.handle(COINS_PRODUCT, earn, function()
        return 500
    end)

    --- piece transfer
    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, string?)
            if gift.amount <= 0 or gift.amount % 1 ~= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - gift.amount }, nil
        end,
    })

    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })

    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })
    --- end piece

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end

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

    --- piece send
    ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId, amount)
        if type(toUserId) ~= "number" or type(amount) ~= "number" then
            return
        end
        inbox.send(player.UserId, toUserId, giftCoins, { amount = amount })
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
