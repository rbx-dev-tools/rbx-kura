-- What one step of `applySteps` runs, whatever its kind (requirements A1, A19): an operation step
-- runs the declared operation's `run` with its arguments; an update step runs its edit, with no
-- arguments, as `update` does (`runEdit`). A name or a slice this instance does not declare is a
-- defect of the game, which raises: the steps of `applyAll` come from handles of this instance.
local OperationTypes = require("../operations/OperationTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function planStep(context: SessionTypes.Context, step: PlayerDataTypes.Step): StoreTypes.Planned
    if step.kind == "operation" then
        local operation = context.operations[step.operation]
        if operation == nil then
            error(`the operation "{step.operation}" is not declared on this instance`, 0)
        end
        local entry = context.slices.slices[operation.slice]
        return {
            slice = operation.slice,
            entry = entry,
            operation = operation,
            run = operation.run,
            args = step.args,
            writes = operation.writes or entry.writes,
            what = `the operation "{operation.name}"`,
        }
    elseif step.kind == "update" then
        local entry = context.slices.slices[step.slice]
        if entry == nil then
            error(`the slice "{step.slice}" is not declared on this instance`, 0)
        end
        local edit = step.edit
        local run: OperationTypes.Run = function(data: unknown, _: unknown): (unknown, unknown)
            return edit(data), nil
        end
        return {
            slice = step.slice,
            entry = entry,
            operation = nil,
            run = run,
            args = nil,
            writes = entry.writes,
            what = `an update of slice "{step.slice}"`,
        }
    else
        return exhaustiveMatch(step.kind)
    end
end

return planStep
