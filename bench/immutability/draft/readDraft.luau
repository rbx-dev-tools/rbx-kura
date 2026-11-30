-- `__index` of a draft: a nested table of the base is handed out as a draft of its own, kept in
-- the parent's copy so later reads and writes reach the same one (Immer and Immut do the same).
local DraftTypes = require("./DraftTypes")
local createDraft = require("./createDraft")
local prepareCopy = require("./prepareCopy")
local stateOf = require("./stateOf")

local function readDraft(proxy: DraftTypes.Table, key: unknown): unknown
    local state = stateOf(proxy) :: DraftTypes.State -- the metatable is only set on drafts
    local value = state.current[key]
    if type(value) ~= "table" or value ~= state.base[key] then
        return value -- a plain value, a draft already made, or a table the operation put there
    end
    -- The cast states what the check above proved.
    local child = createDraft(value :: DraftTypes.Table, state, state.scope)
    prepareCopy(state)[key] = child
    return child
end

return readDraft
