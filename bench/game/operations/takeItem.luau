-- A unique item leaves the profile: dropped, deposited or traded away.
local GameTypes = require("../GameTypes")

local takeItem: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil or not data.items[id] then
        return false
    end
    data.items[id] = nil
    data.rev += 1
    return true
end

return takeItem
