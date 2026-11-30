-- The message handler for xpcall: the error as text, followed by the stack where it was raised, so
-- a caught error still says where it came from. Level 2 skips this handler itself.
local function traceProblem(problem: unknown): string
    return debug.traceback(tostring(problem), 2)
end

return traceProblem
