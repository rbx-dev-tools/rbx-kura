-- An item of the profile goes on the ground (capability `drops`): it leaves `items` for `ground`,
-- and stays the player's. The `drop` operation of the drops module: it moves no value.
local GameTypes = require("../GameTypes")

local dropMark: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil or not data.items[id] then
        return false
    end
    local ground = data.ground or {}
    data.ground = ground
    data.items[id] = nil
    ground[id] = true
    data.rev += 1
    return true
end

return dropMark
