-- The migration `misshape`: a bug of the build that leaves the profile in a shape the game cannot
-- read, its refunds as text, and says it succeeded. A migration step with a validator stops it
-- there (requirement S5); a game that migrates in place keeps the broken profile. The field is one
-- no action of the scenario touches, so a game that kept it plays on and the bench measures the
-- broken record, not a crash of the test game.
local GameTypes = require("../GameTypes")
local asTable = require("../../../src/libraries/asTable")

local migrateMisshape: GameTypes.Operation = function(data)
    data.migrations.misshape = true
    data.rev += 1
    local fields = asTable(data)
    if fields ~= nil then
        fields.refunds = "none"
    end
    return true
end

return migrateMisshape
