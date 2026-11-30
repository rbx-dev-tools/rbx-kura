-- The target side of a gift or of a trade. Applied twice, it shows as twice the amount.
local GameTypes = require("../GameTypes")

local giftCredit: GameTypes.Operation = function(data, args)
    local id, amount = args.id, args.amount
    if id == nil or amount == nil then
        return false
    end
    data.coins += amount
    data.received[id] = (data.received[id] or 0) + amount
    data.rev += 1
    return true
end

return giftCredit
