-- Recipes page: a developer product that gives coins.
local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox
-- global.
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>, game: any, Enum: RobloxEnums)
    --- page
    local COINS_500 = 1234567890 -- the id of your developer product

    local receipts = Receipts.create(store) -- before any player is loaded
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
        return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end
    --- end
end
