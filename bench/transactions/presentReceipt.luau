-- Roblox presents a receipt to a server: its ProcessReceipt runs on a thread of that server, and
-- the purchase counts as granted only once that thread returned PurchaseGranted. A server that
-- crashes before it answers tells Roblox nothing, and Roblox presents the receipt again later.
-- Does not yield.
local ShopTypes = require("./ShopTypes")
local TradeTypes = require("./TradeTypes")

local function presentReceipt(node: TradeTypes.Node, purchase: ShopTypes.Purchase)
    local receipts = node.receipts
    if receipts == nil or node.server.status() ~= "running" then
        return
    end
    purchase.presented += 1
    node.server.spawn(function()
        if receipts.processAsync(purchase.receipt) == "PurchaseGranted" then
            purchase.granted = true
        end
    end)
end

return presentReceipt
