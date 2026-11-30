-- The shallow copy a draft reads and writes once a nested table was reached or a field changed.
local DraftTypes = require("./DraftTypes")

local function prepareCopy(state: DraftTypes.State): DraftTypes.Table
    if not state.copied then
        state.current = table.clone(state.base)
        state.copied = true
    end
    return state.current
end

return prepareCopy
