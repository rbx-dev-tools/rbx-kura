-- An item of the profile that lay on the ground comes back to it: the `restore` operation of the
-- drops module, the inverse of `dropMark`.
local GameTypes = require("../GameTypes")

local dropRestore: GameTypes.Operation = function(data, args)
    local id, ground = args.id, data.ground
    if id == nil or ground == nil or not ground[id] then
        return false
    end
    ground[id] = nil
    data.items[id] = true
    data.rev += 1
    return true
end

return dropRestore
