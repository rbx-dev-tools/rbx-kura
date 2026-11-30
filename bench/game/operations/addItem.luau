-- A unique item enters the profile: picked up or traded for.
local GameTypes = require("../GameTypes")

local addItem: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil then
        return false
    end
    data.items[id] = true
    data.rev += 1
    return true
end

return addItem
