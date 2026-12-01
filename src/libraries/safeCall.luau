-- Runs a function the library does not own (game code, a plug-in, a listener) and catches what it
-- raises (requirement A13). The stack is taken inside the handler of `xpcall`, while the frames of
-- the function that raised still exist: a traceback taken after `pcall` returned only shows the
-- caller.
--
-- Answers like `pcall`, with the failure in front: nil and every value the function returned, or
-- the failure (its message and the stack of the place it was raised) and no value. A function that
-- returns nothing gives the failure alone, so the same helper serves listeners and hooks:
--
--   local failure, value = safeCall(fn, argument)
--   if failure ~= nil then ... end
local LibraryTypes = require("./LibraryTypes")

local function safeCall<T..., A...>(fn: (A...) -> T..., ...: A...): (LibraryTypes.Failure?, T...)
    local failure: LibraryTypes.Failure? = nil
    -- Returns nothing, so the values that follow a failure are none.
    local function handle(problem: unknown)
        local message = if type(problem) == "string" then problem else tostring(problem)
        -- Level 2: the frame that raised, above the handler itself.
        failure = { kind = "Raised", message = message, traceback = debug.traceback(message, 2) }
    end
    -- `xpcall` answers false and what the handler returned when the call raised: nothing here, so
    -- `...` holds no value in that branch whatever its type says.
    local function settle(ok: boolean, ...: T...): (LibraryTypes.Failure?, T...)
        if ok then
            return nil, ...
        end
        return failure or { kind = "Raised", message = "unknown error", traceback = "unknown error" }, ...
    end
    return settle(xpcall(fn, handle, ...))
end

return safeCall
