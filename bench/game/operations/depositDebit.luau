-- The source side of a deposit of coins into a world chest.
local GameTypes = require("../GameTypes")

local depositDebit: GameTypes.Operation = function(data, args)
    local id, amount = args.id, args.amount
    if id == nil or amount == nil or amount < 1 or data.coins < amount or data.deposits[id] ~= nil then
        return false
    end
    data.coins -= amount
    data.deposits[id] = amount
    data.rev += 1
    return true
end

return depositDebit
