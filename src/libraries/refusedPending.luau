-- What crosses a key refused before anything changed: a `Pending` settled as failed from the
-- start, with the reason.
local KuraTypes = require("../KuraTypes")
local LibraryTypes = require("./LibraryTypes")
local createPending = require("./createPending")

local function refusedPending(
    id: string,
    resume: LibraryTypes.Resume,
    raise: (message: string) -> (),
    reason: KuraTypes.Reason,
    detail: unknown?
): KuraTypes.Pending<nil>
    local control = createPending(id, resume, raise)
    control.settle("failed", { ok = false, reason = reason, detail = detail })
    return control.pending
end

return refusedPending
