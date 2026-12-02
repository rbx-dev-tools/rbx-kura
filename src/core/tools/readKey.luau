-- One read of a tool (requirements X2, X5, design 32.8): `read` runs in its own thread and is
-- waited for at most `CALL_TIMEOUT_SECONDS`, as the read of a view is (`readView`). Answers the
-- value read, or why there is none: the error of a read that raised, or that it gave no answer
-- in time. A value of nil with no problem is a key that holds nothing. Yields.
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local callWithin = require("../../libraries/callWithin")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

type Read = { value: unknown }

local function readKey(context: SessionTypes.Context, read: () -> unknown): (unknown, string?)
    local tasks = context.services.tasks
    local answer = callWithin(
        tasks.spawn,
        tasks.delay,
        tasks.resume,
        SessionFormat.CALL_TIMEOUT_SECONDS,
        function(): Read
            return { value = read() }
        end
    )
    if answer.status == "returned" then
        return answer.value.value, nil
    elseif answer.status == "raised" then
        return nil, answer.failure.message
    elseif answer.status == "timeout" then
        return nil, "the read gave no answer in time"
    end
    local unreachable = exhaustiveMatch(answer.status)
    return unreachable, nil
end

return readKey
