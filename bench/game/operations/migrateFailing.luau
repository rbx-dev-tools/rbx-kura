-- The migration `failing`: changes the profile, then throws before it is done. A game that
-- migrates in place is left with half of it.
local GameTypes = require("../GameTypes")

local migrateFailing: GameTypes.Operation = function(data)
    data.rev += 1
    return error("the migration failed half way", 0)
end

return migrateFailing
