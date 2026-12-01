-- A transfer refused before anything changed: a `Pending` that is settled as failed from the
-- start, with the reason.
local PlayerDataTypes = require("../../PlayerDataTypes")
local createPending = require("./createPending")

local function refusedPending(
    id: string,
    raise: (message: string) -> (),
    reason: PlayerDataTypes.Reason,
    detail: unknown?
): PlayerDataTypes.Pending<nil>
    local control = createPending(id, raise)
    control.settle("failed", { ok = false, reason = reason, detail = detail })
    return control.pending
end

return refusedPending
