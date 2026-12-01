-- `__newindex` of a draft: every write lands in the copy, and marks the draft and its parents.
local DraftTypes = require("./DraftTypes")
local markModified = require("./markModified")
local stateOf = require("./stateOf")

local function writeDraft(proxy: DraftTypes.Table, key: unknown, value: unknown)
    local state = stateOf(proxy) :: DraftTypes.State -- the metatable is only set on drafts
    if not state.modified and state.base[key] == value and value ~= nil then
        return -- writing back the same value changes nothing
    end
    markModified(state)
    state.current[key] = value -- markModified made the copy
end

return writeDraft
