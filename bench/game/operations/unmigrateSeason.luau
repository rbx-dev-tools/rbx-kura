-- The way back of the migration `season` (requirement S3): takes its mark off, so the value is the
-- shape a build without the step reads. It runs on a copy the save writes in the older pair, never
-- on the live value. `rev` stays as it is: the player's progress did not go back, and the next load
-- by a build that knows the step runs it again.
local GameTypes = require("../GameTypes")

local unmigrateSeason: GameTypes.Operation = function(data)
    local kept: { [string]: boolean } = {}
    for name, ran in data.migrations do
        if name ~= "season" then
            kept[name] = ran
        end
    end
    data.migrations = kept
    return true
end

return unmigrateSeason
