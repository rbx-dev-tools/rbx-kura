-- The migration `renameGame`: marks the profile as migrated, as `stamp` does. On the core it will
-- also move the game's slice to another key once the moves between slices are built (requirement
-- S6, the scenario `sliceRenamedDuringRollout`); a library with no slices can only mark it.
local GameTypes = require("../GameTypes")

local migrateRenameGame: GameTypes.Operation = function(data)
    data.migrations.renameGame = true
    data.rev += 1
    return true
end

return migrateRenameGame
