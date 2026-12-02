-- Receipts page: the server Script that wires the shop module to the engine.
local declare = require("./receipts")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox
-- global. The library finds the engine itself.
return function(game: any, Enum: RobloxEnums)
    --- page
    local _storage = game -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = require("../../../../src") -- shown: local Kura = require(ServerStorage.Packages.Kura)
    local declareShop = declare -- shown: local declareShop = require(ServerStorage.Game.shop) -- the module above

    local store = Kura.createStore({ storeName = "mygame" })
    local shop = declareShop(store) -- before any player is loaded
    Kura.bindPlayersAsync(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
        return if shop.receipts.processAsync(receiptInfo) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end
    --- end
end
