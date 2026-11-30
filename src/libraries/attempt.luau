-- Runs a function that returns nothing and gives back the text of its error, or nil when it ran
-- to its end: a listener or a cleanup that throws must not stop its caller.
local function attempt(run: () -> ()): string?
    local message: string? = nil
    xpcall(run, function(problem: unknown)
        message = tostring(problem)
    end)
    return message
end

return attempt
