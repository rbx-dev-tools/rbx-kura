-- A copy of a tape without its trailing zeros: a replay draws 0 past the end of a tape, so both
-- replay the same run.
local SimTypes = require("../sim/SimTypes")

local function trimTape(tape: SimTypes.Tape): SimTypes.Tape
    local copy = table.clone(tape)
    while #copy > 0 and copy[#copy] == 0 do
        table.remove(copy)
    end
    return copy
end

return trimTape
