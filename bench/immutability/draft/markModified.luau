-- Marks a draft and every draft above it as modified, so finishing keeps their copies.
local DraftTypes = require("./DraftTypes")
local prepareCopy = require("./prepareCopy")

local function markModified(state: DraftTypes.State)
    local current: DraftTypes.State | false = state
    while current and not current.modified do
        current.modified = true
        prepareCopy(current)
        current = current.parent
    end
end

return markModified
