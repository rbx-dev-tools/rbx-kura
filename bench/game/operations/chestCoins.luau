-- The target side of a deposit of coins: the chest keeps the deposit by id. A chest has the
-- shape of two fields of a profile, so the operation is written on that shape.
local GameTypes = require("../GameTypes")

local chestCoins: GameTypes.Operation = function(data, args)
    local id, amount = args.id, args.amount
    if id == nil or amount == nil then
        return false
    end
    data.deposits[id] = amount
    return true
end

return chestCoins
