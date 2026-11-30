-- The migration `misshape`: a bug of the build that leaves the profile in a shape the game cannot
-- read, the coins as text, and says it succeeded. A migration step with a validator stops it there
-- (requirement S5); a game that migrates in place keeps the broken profile.
local GameTypes = require("../GameTypes")
local asTable = require("../../../src/libraries/asTable")

local migrateMisshape: GameTypes.Operation = function(data)
    data.migrations.misshape = true
    data.rev += 1
    local fields = asTable(data)
    if fields ~= nil then
        fields.coins = tostring(data.coins)
    end
    return true
end

return migrateMisshape
