-- The part of one step of `applySteps` that runs game code (requirement A12): the operation's
-- `run`, the totals and uniques of its slice, the slice's validator and codec through
-- `checkSlice`, and `once`. `applySteps` calls it through `callGame`, so one coroutine covers
-- every function of the game the step calls, and a raise or a yield in any of them refuses the
-- step with nothing changed.
local OperationTypes = require("../operations/OperationTypes")
local SliceTypes = require("../slices/SliceTypes")
local StoreTypes = require("./StoreTypes")
local checkSlice = require("../slices/checkSlice")
local runOperation = require("../operations/runOperation")

local function runStep(
    operation: OperationTypes.Entry,
    entry: SliceTypes.Entry,
    old: unknown,
    args: unknown,
    settings: OperationTypes.WriteSettings
): StoreTypes.Ran
    local outcome = runOperation(operation, entry, old, args, settings)
    local ran: StoreTypes.Ran = { outcome = outcome, refusal = nil, detail = nil, once = nil }
    if not outcome.applied then
        return ran
    end
    if outcome.changed then
        ran.refusal, ran.detail = checkSlice(entry, outcome.data)
    end
    local once = operation.once
    if ran.refusal == nil and once ~= nil then
        ran.once = once(args)
    end
    return ran
end

return runStep
