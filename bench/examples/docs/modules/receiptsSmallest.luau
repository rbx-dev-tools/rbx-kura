-- Receipts page: the smallest shop, a whole server Script that sells 100 coins for Robux. Its
-- spec runs it on the memory world through `createFakeRoblox`.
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

    local COINS_100 = 1234567890 -- the id of your developer product

    local store = Kura.createStore({ storeName = "mygame" })
    local receipts = Receipts.create(store) -- before any player is loaded

    local coins = store.slice({ key = "coins", default = { balance = 0 } })
    local addCoins = coins.operation({
        name = "Coins.add",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })

    -- Buying the product runs `addCoins` on the buyer, with 100.
    receipts.handle(COINS_100, addCoins, function(_receipt)
        return 100
    end)

    Kura.bindPlayersAsync(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    -- Roblox calls this for every purchase, and again until it answers PurchaseGranted.
    game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
        return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end
    --- end
end
