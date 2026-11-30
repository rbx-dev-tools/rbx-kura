-- The migration `stamp`: marks the profile as migrated.
local GameTypes = require("../GameTypes")

local migrateStamp: GameTypes.Operation = function(data)
    data.migrations.stamp = true
    data.rev += 1
    return true
end

return migrateStamp
