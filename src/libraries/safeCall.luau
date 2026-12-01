-- Runs a function the library does not own (game code, a plug-in, a listener) and catches what it
-- raises (requirement A13). The stack is taken inside the handler of `xpcall`, while the frames of
-- the function that raised still exist: a traceback taken after `pcall` returned only shows the
-- caller. Returns the value, or the message and the traceback of the error.
--
-- A function that returns several values is called through a closure that packs them.
local LibraryTypes = require("./LibraryTypes")

local function safeCall<R, A...>(fn: (A...) -> R, ...: A...): LibraryTypes.Caught<R>
    local failure: LibraryTypes.Failure? = nil
    local function handle(problem: unknown)
        local message = if type(problem) == "string" then problem else tostring(problem)
        -- Level 2: the frame that raised, above the handler itself.
        failure = { kind = "Raised", message = message, traceback = debug.traceback(message, 2) }
    end
    local ok, value = xpcall(fn, handle, ...)
    if ok then
        return { ok = true, value = value }
    end
    return {
        ok = false,
        failure = failure or { kind = "Raised", message = "unknown error", traceback = "unknown error" },
    }
end

return safeCall
