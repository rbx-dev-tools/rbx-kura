-- Runs `recipe` on a draft of `base` and returns the new value (option C, after Immer's
-- `produce`): only the tables on a changed path are copied; everything else is the old value's
-- own table. The recipe changes the draft, or returns a new value without changing it. Every
-- draft is revoked at the end, so one kept by a closure raises when used. `stats.transient`
-- counts the drafts made, for the measures.
local DraftFormat = require("./DraftFormat")
local DraftTypes = require("./DraftTypes")
local createDraft = require("./createDraft")
local createScope = require("./createScope")
local finishDraft = require("./finishDraft")
local stateOf = require("./stateOf")

local function produce<T>(base: T, recipe: (draft: T) -> T?, stats: { transient: number }?): T
    local scope = createScope()
    -- The cast is the draft's whole point: a proxy that the recipe reads and writes as a T.
    local root = createDraft((base :: any) :: DraftTypes.Table, false, scope)
    local rootState = stateOf(root) :: DraftTypes.State
    local ok, returned = pcall(recipe, (root :: any) :: T)
    local result: unknown = nil
    if ok then
        if returned == nil or (returned :: any) == root then
            result = finishDraft(rootState)
        elseif rootState.modified then
            ok, returned = false, DraftFormat.RETURNED :: any
        else
            result = returned
        end
    end
    for _, state in scope.states do
        state.revoked = true
    end
    if stats ~= nil then
        stats.transient += scope.created
    end
    if not ok then
        error(returned, 0)
    end
    return (result :: any) :: T -- finishDraft gives back a T: the base, or its changed copy
end

return produce
