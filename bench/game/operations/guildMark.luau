-- The player's side of a guild join (design 34): the record keeps the id of the join that made the
-- player a member, set with the intent.
local GameTypes = require("../GameTypes")

local guildMark: GameTypes.Operation = function(data, args)
    local id = args.id
    if id == nil then
        return false
    end
    data.guild = id
    data.rev += 1
    return true
end

return guildMark
