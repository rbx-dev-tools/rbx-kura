-- The player buys a developer product. Only a player who is really there can buy; the platform
-- then calls ProcessReceipt on its own thread until the game answers PurchaseGranted.
local GameContextTypes = require("./GameContextTypes")

local buyProduct: GameContextTypes.Action = function(context, slot)
    if context.platform.whereIs(slot.userId) == context.server.name then
        context.platform.purchase(slot.userId)
    end
end

return buyProduct
