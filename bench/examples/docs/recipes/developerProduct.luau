-- Recipes page: a developer product that gives coins.
local PlayerData = require("../../../../src")

-- `game` and `Enum` are `any` here: the standard platform the analysis runs on knows no Roblox
-- global.
return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<{ balance: number }>, game: any, Enum: any)
    --- page
    local COINS_500 = 1234567890 -- the id of your developer product

    local receipts = PlayerData.createReceipts(playerData) -- before any player is loaded
    local purchase = coins.operation({
        name = "Coins.purchase",
        category = "Purchase",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    -- The coins and the purchase id are saved in the same write.
    receipts.handle(COINS_500, purchase, function(_receipt)
        return 500
    end)

    game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
        -- "PurchaseGranted" once that write is saved, else "NotProcessedYet": Roblox asks again.
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end
    --- end
end
