-- Grants a developer product. The purchase id and the grant are one change (requirement T5).
local GameFormat = require("../GameFormat")
local GameTypes = require("../GameTypes")

local grantPurchase: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil then
        return false
    end
    data.purchases[id] = (data.purchases[id] or 0) + 1
    data.coins += GameFormat.PRODUCT_COINS
    data.rev += 1
    return true
end

return grantPurchase
