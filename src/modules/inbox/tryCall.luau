-- Runs `fn` and returns the text of the error it threw, or nil when it returned. The one place
-- the module catches an error, so both type solvers see the same plain result.
local function tryCall(fn: () -> ()): string?
    local message: string? = nil
    xpcall(fn, function(problem: unknown)
        message = tostring(problem)
    end)
    return message
end

return tryCall
