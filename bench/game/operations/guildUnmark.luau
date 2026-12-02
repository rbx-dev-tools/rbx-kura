-- The player's side of a guild leave (`args.text`, the mark the leave saw), and the way back of a
-- join the guild refused (`args.id`, the join itself). It clears the mark only when it is still the
-- one named: a refused join answered after the player left and joined again leaves the newer
-- membership alone. Never refuses: a way back that refused would leave the intent in the record.
local GameTypes = require("../GameTypes")

local guildUnmark: GameTypes.Operation = function(data, args)
    local mark = args.text or args.id
    if mark ~= nil and data.guild == mark then
        data.guild = nil
        data.rev += 1
    end
    return true
end

return guildUnmark
