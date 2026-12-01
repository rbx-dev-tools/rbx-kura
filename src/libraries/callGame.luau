-- Calls a function of the game (requirement A12, design 20.3): what it raises is caught with its
-- stack (`safeCall`), and with `detect` it runs in a coroutine made for the call, so a function
-- that yields is found at once. A coroutine that is not dead after its first resume has yielded:
-- the answer is a `Yielded` failure that names the function by the stack of the suspended thread,
-- and the thread is closed (`coroutine.close`, as the owner's `noYield` does), so the rest of the
-- function never runs, whoever resumes the thread later. What the engine does when it resumes a
-- closed thread after a `task.wait` or a data store call is the conformance measurement
-- `closedThreadResumed`; Lune does nothing and says nothing (requirements, section 0).
--
-- Answers like `safeCall`: nil and every value the function returned, or the failure first. After
-- a `Yielded` failure the values that follow are what the function yielded, and mean nothing.
--
-- The check uses no engine API and no frame event, so the memory world and the bench see it too,
-- and it never yields itself: a script that runs about ten seconds without yielding is stopped,
-- but a check must not add a yield the game did not ask for (requirements, section 0).
local LibraryTypes = require("./LibraryTypes")
local safeCall = require("./safeCall")

local MESSAGE = "game code yielded where it must not (A12)"

local function callGame<T..., A...>(detect: boolean, fn: (A...) -> T..., ...: A...): (LibraryTypes.Failure?, T...)
    if not detect then
        return safeCall(fn, ...)
    end
    -- `coroutine.wrap` keeps the types of the call; the thread itself is taken from inside.
    local thread: thread? = nil
    local run = coroutine.wrap(function(...: A...): (LibraryTypes.Failure?, T...)
        thread = coroutine.running()
        return safeCall(fn, ...)
    end)
    local function settle(failure: LibraryTypes.Failure?, ...: T...): (LibraryTypes.Failure?, T...)
        local suspended = thread
        if suspended == nil or coroutine.status(suspended) == "dead" then
            return failure, ...
        end
        local yielded: LibraryTypes.Failure =
            { kind = "Yielded", message = MESSAGE, traceback = debug.traceback(suspended, MESSAGE) }
        coroutine.close(suspended)
        return yielded, ...
    end
    return settle(run(...))
end

return callGame
