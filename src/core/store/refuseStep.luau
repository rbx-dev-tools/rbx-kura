-- The refusal of one step of `applySteps`, naming it (requirement A19): its position, the name of
-- its operation (nil for an update step), its slice, and why, typed by what refused it
-- (`PlayerDataTypes.StepCause`), so a game says which part of a change failed without parsing a
-- message.
local PlayerDataTypes = require("../../PlayerDataTypes")
local StoreTypes = require("./StoreTypes")

local function refuseStep(
    reason: PlayerDataTypes.Reason,
    detail: unknown?,
    index: number,
    planned: StoreTypes.Planned,
    cause: PlayerDataTypes.StepCause
): StoreTypes.Outcome
    local operation = planned.operation
    return {
        ok = false,
        reason = reason,
        detail = detail,
        value = nil,
        step = {
            index = index,
            operation = if operation ~= nil then operation.name else nil,
            slice = planned.slice,
            cause = cause,
        },
    }
end

return refuseStep
