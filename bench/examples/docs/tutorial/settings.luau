-- Getting started, step 7: the game of step 6, and a setting the player changes: a slice with
-- nothing of value, read and updated with no operation. Its pieces are the lines the page shows.
local InboxModule = require("../../../../modules/inbox")
local ReceiptsModule = require("../../../../modules/receipts")
local TutorialTypes = require("./TutorialTypes")

-- The Roblox globals are parameters: see `TutorialTypes.Script`.
return function(
    game: any,
    task: any,
    Instance: any,
    Enum: RobloxEnums,
    warn: (message: string) -> (),
    workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = library -- shown: local Kura = require(ServerStorage.Packages.Kura)
    local Inbox = InboxModule -- shown: local Inbox = require(ServerStorage.Packages.Inbox)
    local Receipts = ReceiptsModule -- shown: local Receipts = require(ServerStorage.Packages.Receipts)

    local store = Kura.createStore({ storeName = "mygame" })
    local receipts = Receipts.create(store)
    local inbox = Inbox.create(store)

    type Coins = { balance: number }
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    type Inventory = { items: { [string]: boolean } }
    local inventory = store.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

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

    --- piece slice
    local settings = store.slice({ key = "settings", default = { music = true } })
    --- end piece

    Kura.bindPlayersAsync(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end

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

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = store.applyAll({
            store.step(player.UserId, spend, SWORD_PRICE),
            store.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        elseif result.reason == "Refused" then
            -- `detail` is the string your operation refused with.
            local why = result.detail
            ShopMessage:FireClient(
                player,
                if why == "NotEnough" then `You need {SWORD_PRICE} coins.` else "You have a sword already."
            )
        elseif result.reason == "NotConfirmed" or result.reason == "Busy" then
            ShopMessage:FireClient(player, "The shop is busy for a moment. Try again.")
        else
            ShopMessage:FireClient(player, "You cannot buy right now.")
        end
    end)

    ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId, amount)
        if type(toUserId) ~= "number" or type(amount) ~= "number" then
            return
        end
        inbox.send(player.UserId, toUserId, giftCoins, { amount = amount })
    end)

    --- piece remotes
    ReplicatedStorage.ToggleMusic.OnServerEvent:Connect(function(player)
        settings.update(player.UserId, function(data)
            data.music = not data.music
            return data
        end)
    end)

    ReplicatedStorage.GetSettings.OnServerInvoke = function(player)
        return store.read(player.UserId, settings)
    end
    --- end piece

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            store.apply(player.UserId, earn, 10)
        end
    end
    --- end
end
