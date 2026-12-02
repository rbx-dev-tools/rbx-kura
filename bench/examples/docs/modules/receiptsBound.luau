-- Receipts page: the per-product handlers of `BindReceiptHandler`, instead of `ProcessReceipt`.
local Receipts = require("../../../../modules/receipts")

-- `MarketplaceService` is `any` here: the standard platform the analysis runs on knows no Roblox
-- global. `Enum` has the shape of the Roblox one (`.lune/definitions`).
return function(MarketplaceService: any, Enum: RobloxEnums, receipts: Receipts.Receipts)
    --- page
    MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receiptInfo)
        return if receipts.processBoundAsync(receiptInfo) == "Processed"
            then Enum.ReceiptDecision.Processed
            else Enum.ReceiptDecision.NotProcessedYet
    end, receipts.products())
    --- end
end
