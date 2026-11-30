-- The target side of a deposit of an item: the chest holds the item.
local GameTypes = require("../GameTypes")

local chestItem: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil then
        return false
    end
    data.items[id] = true
    return true
end

return chestItem
