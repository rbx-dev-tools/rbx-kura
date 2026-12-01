-- Receipts page: the per-product handlers of `BindReceiptHandler`, instead of `ProcessReceipt`.
local PlayerData = require("../../../../src")

-- `MarketplaceService` and `Enum` are `any` here: the standard platform the analysis runs on knows
-- no Roblox global.
return function(MarketplaceService: any, Enum: any, receipts: PlayerData.Receipts)
    --- page
    MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receiptInfo)
        return Enum.ReceiptDecision[receipts.processBound(receiptInfo)]
    end, receipts.products())
    --- end
end
