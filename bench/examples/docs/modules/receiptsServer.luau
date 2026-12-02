-- Receipts page: the server Script that wires the shop module to the engine.
local declare = require("./receipts")

-- `game` and `Enum` are `any` here: the standard platform the analysis runs on knows no Roblox
-- global. The library finds the engine itself.
return function(game: any, Enum: any)
    --- page
    local _storage = game -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require("../../../../src") -- shown: local PlayerData = require(ServerStorage.PlayerData)
    local declareShop = declare -- shown: local declareShop = require(ServerStorage.Game.shop) -- the module above

    local playerData = PlayerData.createPlayerData({ game = "mygame", dataVersion = 1 })
    local shop = declareShop(playerData) -- before any player is loaded
    PlayerData.bindPlayers(playerData, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[shop.receipts.process(receiptInfo)]
    end
    --- end
end
