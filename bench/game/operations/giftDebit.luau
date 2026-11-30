-- The source side of a gift or of a trade: the coins leave, and the gift is kept by id.
local GameTypes = require("../GameTypes")

local giftDebit: GameTypes.Operation = function(data, args)
    local id, amount = args.id, args.amount
    if id == nil or amount == nil or amount < 1 or data.coins < amount or data.sent[id] ~= nil then
        return false
    end
    data.coins -= amount
    data.sent[id] = amount
    data.rev += 1
    return true
end

return giftDebit
