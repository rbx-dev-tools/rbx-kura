-- The value a draft stands for once its operation ended: the base itself when nothing under it
-- changed (sharing kept by construction), otherwise its copy with every draft inside replaced by
-- its own finished value. Tables the operation built are searched for drafts too, down to the
-- first frozen table: a frozen table came from the old value and holds none.
local DraftTypes = require("./DraftTypes")
local stateOf = require("./stateOf")

local function finishDraft(state: DraftTypes.State): DraftTypes.Table
    local function resolve(value: unknown): unknown
        local inner = stateOf(value)
        if inner ~= nil then
            return finishDraft(inner)
        end
        if type(value) ~= "table" or table.isfrozen(value :: DraftTypes.Table) then
            return value
        end
        -- The cast states what the check above proved.
        local built = value :: DraftTypes.Table
        for key, item in built do
            local resolved = resolve(item)
            if resolved ~= item then
                built[key] = resolved
            end
        end
        return built
    end

    if state.finished then
        return state.final
    end
    if not state.modified then
        state.final, state.finished = state.base, true
        return state.base
    end
    local copy = state.current -- a modified draft always has its copy
    state.final, state.finished = copy, true
    local base = state.base
    for key, value in copy do
        if value ~= base[key] then
            local resolved = resolve(value)
            if resolved ~= value then
                copy[key] = resolved
            end
        end
    end
    return copy
end

return finishDraft
