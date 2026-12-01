-- Receipts page: the server Script that wires the shop module to the engine.
local declare = require("./receipts")

-- `game`, `task`, `Instance` and `Enum` are `any` here: the standard platform the analysis runs on
-- knows no Roblox global, nor `warn`.
return function(game: any, task: any, Instance: any, Enum: any, warn: (message: string) -> ())
    --- page
    local _storage = game -- shown: local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require("../../../../src") -- shown: local PlayerData = require(ServerStorage.PlayerData)
    local declareShop = declare -- shown: local declareShop = require(ServerStorage.Game.shop) -- the module above

    local services = PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    local shop = declareShop(playerData) -- before any player is loaded
    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[shop.receipts.process(receiptInfo)]
    end
    --- end
end
