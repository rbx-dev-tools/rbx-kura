-- `safeCall` for a function that returns nothing (a listener, a cleanup, a hook): nil when it ran
-- to its end, or the error it raised with the stack of the place it was raised (requirement A13).
local LibraryTypes = require("./LibraryTypes")
local safeCall = require("./safeCall")

local function safeRun<A...>(fn: (A...) -> (), ...: A...): LibraryTypes.Failure?
    local caught = safeCall(function(...: A...): boolean
        fn(...)
        return true
    end, ...)
    return if caught.ok then nil else caught.failure
end

return safeRun
