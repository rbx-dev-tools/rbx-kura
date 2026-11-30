-- Withdraws what a refunded purchase granted (requirement T6). The coins may go below zero.
local GameFormat = require("../GameFormat")
local GameTypes = require("../GameTypes")

local refundPurchase: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil then
        return false
    end
    data.refunds[id] = (data.refunds[id] or 0) + 1
    data.coins -= GameFormat.PRODUCT_COINS
    data.rev += 1
    return true
end

return refundPurchase
