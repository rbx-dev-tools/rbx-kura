-- Receipts page: two stores on one server, each with its receipts module, and the one
-- ProcessReceipt a server has, which hands each receipt to the module that sells its product.
local ReceiptsModule = require("../../../../modules/receipts")
local TutorialTypes = require("../tutorial/TutorialTypes")

-- The Roblox globals are parameters: see `TutorialTypes.Script`.
return function(
    game: any,
    _task: any,
    _Instance: any,
    Enum: RobloxEnums,
    _warn: (message: string) -> (),
    _workspace: any,
    library: TutorialTypes.Library
)
    --- page
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = library -- shown: local Kura = require(ServerStorage.Packages.Kura)
    local Receipts = ReceiptsModule -- shown: local Receipts = require(ServerStorage.Packages.Receipts)

    local COINS_100, PET_EGG = 1234567890, 1234567891 -- the ids of your developer products

    -- Two stores: the players' coins, and their pets in a store of its own.
    local players = Kura.createStore({ storeName = "players" })
    local pets = Kura.createStore({ storeName = "pets" })
    local playerReceipts = Receipts.create(players) -- before any player is loaded
    local petReceipts = Receipts.create(pets)

    local coins = players.slice({ key = "coins", default = { balance = 0 } })
    local addCoins = coins.operation({
        name = "Coins.add",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    playerReceipts.handle(COINS_100, addCoins, function(_receipt)
        return 100
    end)

    local eggs = pets.slice({ key = "eggs", default = { count = 0 } })
    local addEgg = eggs.action({
        name = "Eggs.add",
        run = function(data)
            data.count += 1
            return data, nil
        end,
    })
    petReceipts.handle(PET_EGG, addEgg, function(_receipt)
        return nil
    end)

    local messages = {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    }
    Kura.bindPlayers(players, messages)
    Kura.bindPlayers(pets, messages)

    -- A server has ONE ProcessReceipt: a second assignment replaces the first. So one function
    -- hands each receipt to the module that sells its product.
    game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
        local receipts = playerReceipts
        if table.find(petReceipts.products(), receiptInfo.ProductId) ~= nil then
            receipts = petReceipts
        end
        return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end
    --- end
end
