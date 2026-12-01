-- `__len` of a draft: the length of its current content.
local DraftTypes = require("./DraftTypes")
local stateOf = require("./stateOf")

local function measureDraft(proxy: DraftTypes.Table): number
    local state = stateOf(proxy) :: DraftTypes.State -- the metatable is only set on drafts
    return #state.current
end

return measureDraft
