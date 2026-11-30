-- Runs a function that returns nothing and gives back the text of its error with the stack it was
-- raised on, or nil when it ran to its end: a listener or a cleanup that throws must not stop its
-- caller. The stack is taken inside the handler: it is gone once the call has returned.
local function attempt(run: () -> ()): string?
    local message: string? = nil
    xpcall(run, function(problem: unknown)
        message = debug.traceback(tostring(problem), 2)
    end)
    return message
end

return attempt
