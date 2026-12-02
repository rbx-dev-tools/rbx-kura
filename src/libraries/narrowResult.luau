-- A `Result` of the core's plumbing, whose reason is any `Reason`, as the `Result` of one call
-- with that call's reasons (requirement A13): `narrowReason` checks the reason.
local ResultTypes = require("../ResultTypes")
local narrowReason = require("./narrowReason")

local function narrowResult<R, E>(
    result: ResultTypes.Result<R>,
    allowed: { E },
    call: string,
    unexpected: (message: string) -> ()
): ResultTypes.ResultOf<R, E>
    if result.ok then
        return { ok = true, value = result.value }
    end
    return { ok = false, reason = narrowReason(result.reason, allowed, call, unexpected), detail = result.detail }
end

return narrowResult
