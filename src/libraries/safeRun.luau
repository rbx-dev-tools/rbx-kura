-- `safeCall` for a function that returns nothing (a listener, a cleanup, a hook): nil when it ran
-- to its end, or the error it raised with the stack of the place it was raised (requirement A13).
-- The same answer as `safeCall`, kept to one value for the callers that store it.
local LibraryTypes = require("./LibraryTypes")
local safeCall = require("./safeCall")

local function safeRun<A...>(fn: (A...) -> (), ...: A...): LibraryTypes.Failure?
    return (safeCall(fn, ...))
end

return safeRun
