-- The state of a draft, or nil when the value is not a draft. Raises when the draft was revoked,
-- or when the value is a `table.clone` of a draft: the clone carries the state and the metatable,
-- and would otherwise read and write the original draft as if it were a separate table.
local DraftFormat = require("./DraftFormat")
local DraftTypes = require("./DraftTypes")

local function stateOf(value: unknown): DraftTypes.State?
    if type(value) ~= "table" then
        return nil
    end
    -- The cast states what the check above proved: Luau will not index a value refined to `table`.
    local found = rawget(value :: DraftTypes.Table, DraftFormat.STATE)
    if found == nil then
        return nil
    end
    -- Only createDraft stores a value under the private key, and it stores a state.
    local state = found :: DraftTypes.State
    if state.revoked then
        error(DraftFormat.REVOKED, 3)
    end
    if state.proxy ~= value then
        error(DraftFormat.CLONED, 3)
    end
    return state
end

return stateOf
