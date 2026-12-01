-- An item the player dropped is picked up by someone else: it leaves `ground` for good. The debit
-- of the pick-up transfer of the drops module, whose credit is `addItem`.
local GameTypes = require("../GameTypes")

local takeDropped: GameTypes.Operation = function(data, args)
    local id, ground = args.id, data.ground
    if id == nil or ground == nil or not ground[id] then
        return false
    end
    ground[id] = nil
    data.rev += 1
    return true
end

return takeDropped
