-- Runs named operations on the memory of one session a plug-in holds a handle of, all or
-- nothing, and says whether they were accepted and which slices they touch (design 11.1). This
-- is how a transaction tries the steps of a participant before anything is written, and applies
-- them once it committed: decided steps are run for the plug-in that reserves their slices,
-- `owner`, and for nobody else (`applySteps`).
--
-- Nothing here raises, as in `applyNamed`: a name this build does not declare answers
-- "UnknownOperation" and an operation that throws answers "Raised", because the names and the
-- arguments may come from a record another build wrote.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local applySteps = require("./applySteps")

local function trySteps(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    steps: { PlayerDataTypes.NamedStep },
    mode: PlayerDataTypes.StepsMode,
    counterpart: string?,
    owner: PlayerDataTypes.Plugin?
): PlayerDataTypes.Tried
    local slices: { string } = {}
    local named: { PlayerDataTypes.Step } = {}
    for _, step in steps do
        local operation = context.operations[step.operation]
        if operation == nil then
            return { ok = false, reason = "UnknownOperation", detail = step.operation, slices = {} }
        end
        if table.find(slices, operation.slice) == nil then
            table.insert(slices, operation.slice)
        end
        table.insert(named, { id = session.id, operation = step.operation, args = step.args })
    end
    table.sort(slices)
    local outcome: StoreTypes.Outcome? = nil
    -- The stack is taken where the error is raised: it is gone once the call has returned.
    local problem: string? = nil
    xpcall(function()
        outcome = applySteps(context, session, named, counterpart, mode, owner)
    end, function(raised: unknown)
        problem = debug.traceback(tostring(raised), 2)
    end)
    if outcome == nil then
        return { ok = false, reason = "Raised", detail = problem, slices = slices }
    elseif not outcome.ok then
        return { ok = false, reason = outcome.reason or "Refused", detail = outcome.detail, slices = slices }
    end
    return { ok = true, slices = slices }
end

return trySteps
