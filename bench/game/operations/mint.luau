-- The player finds a unique item, whose id is never reused.
local GameTypes = require("../GameTypes")

local mint: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil or data.items[id] then
        return false
    end
    data.items[id] = true
    data.rev += 1
    return true
end

return mint
