-- Calls a function of the game (requirement A12, design 20.3): what it raises is caught with its
-- stack (`safeCall`), and with `detect` it runs in a coroutine made for the call, so a function
-- that yields is found at once. A coroutine that is not dead after its first resume has yielded:
-- the answer is a `Yielded` failure that names the function by the stack of the suspended thread.
-- The thread is left to whoever resumes it (the engine, after a `task.wait`), and what it does
-- then is ignored.
--
-- The check uses no engine API and no frame event, so the memory world and the bench see it too,
-- and it never yields itself: a script that runs about ten seconds without yielding is stopped,
-- but a check must not add a yield the game did not ask for (requirements, section 0).
local LibraryTypes = require("./LibraryTypes")
local safeCall = require("./safeCall")

local function callGame<R, A...>(detect: boolean, fn: (A...) -> R, ...: A...): LibraryTypes.Caught<R>
    if not detect then
        return safeCall(fn, ...)
    end
    local caught: LibraryTypes.Caught<R>? = nil
    local thread = coroutine.create(function(...: A...)
        caught = safeCall(fn, ...)
    end)
    coroutine.resume(thread, ...)
    if coroutine.status(thread) ~= "dead" or caught == nil then
        local message = "game code yielded where it must not (A12)"
        local failure: LibraryTypes.Failure =
            { kind = "Yielded", message = message, traceback = debug.traceback(thread, message) }
        return { ok = false, failure = failure }
    end
    return caught
end

return callGame
