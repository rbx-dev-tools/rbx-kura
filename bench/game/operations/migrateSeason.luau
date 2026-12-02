-- The migration `season`: marks the profile as migrated, as `stamp` does. Unlike `stamp`, it has a
-- way back (`unmigrateSeason`), so a build that knows it can still write the pair of a build that
-- does not (requirement S3, the scenario `twoStepRollout`).
local GameTypes = require("../GameTypes")

local migrateSeason: GameTypes.Operation = function(data)
    data.migrations.season = true
    data.rev += 1
    return true
end

return migrateSeason
