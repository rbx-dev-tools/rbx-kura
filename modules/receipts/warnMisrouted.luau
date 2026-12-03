-- Warns when a receipt reached a module with no handler for its product while the receipts of
-- another store of this server handle it (review m145, point 5): the game gave ProcessReceipt (or
-- the filter of BindReceiptHandler) to the wrong module, most often because two scripts each
-- assigned ProcessReceipt and the second replaced the first. The receipt stays NotProcessedYet,
-- and Roblox asks again: nothing is lost, but nothing is granted until the game routes it.
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local serverReceipts = require("./serverReceipts")

local function warnMisrouted(context: ReceiptTypes.Context, receipt: ReceiptTypes.ReceiptInfo)
    local window = context.host.services.writes
    local others = if window ~= nil then serverReceipts[window] else nil
    if others == nil then
        return
    end
    -- `pairs`: a weak list may have lost a module whose store is gone.
    for _, other in pairs(others) do
        if other ~= context and other.grants[receipt.ProductId] ~= nil then
            local handler = other.store.nameOf(receipt.PlayerId).store
            local called = context.store.nameOf(receipt.PlayerId).store
            context.host.services.report.warn(
                `receipts: the product {receipt.ProductId} is handled by the receipts of the store "{handler}", `
                    .. `but the receipt reached those of the store "{called}": a server has one ProcessReceipt, `
                    .. `so give it one function that calls the receipts module whose products() holds the product`
            )
            context.host.services.report.count(ReceiptFormat.COUNT_MISROUTED, 1)
            return
        end
    end
end

return warnMisrouted
