-- Runs a call that yields in its own thread and waits for it at most `seconds`. A call with no
-- answer by then is abandoned where it stands: it may still land later, which is why its outcome
-- is unknown and not failed (design 5.1, `CALL_TIMEOUT_SECONDS`).
local LibraryTypes = require("./LibraryTypes")
local createGate = require("./createGate")

export type Answer<R> = { status: "returned", value: R } | { status: "raised", message: string } | { status: "timeout" }

-- Instantiated through a typed variable: one solver does not infer T from the annotation of the
-- result alone.
local createFlag: (raise: (message: string) -> ()) -> LibraryTypes.Gate<boolean> = createGate

local function callWithin<R>(
    spawn: (fn: () -> ()) -> (),
    delay: LibraryTypes.Delay,
    raise: (message: string) -> (),
    seconds: number,
    call: () -> R
): Answer<R>
    local answered = createFlag(raise)
    local answer: Answer<R> = { status = "timeout" }
    spawn(function()
        local ok, result = pcall(call)
        if ok then
            answer = { status = "returned", value = result }
        else
            answer = { status = "raised", message = tostring(result) }
        end
        answered.open(true)
    end)
    answered.awaitFor(delay, seconds)
    return answer
end

return callWithin
