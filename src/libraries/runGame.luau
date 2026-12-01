-- `callGame` for a function of the game that returns nothing (a listener, a hook): nil when it ran
-- to its end, or how it failed, raised or yielded, with the stack (requirement A12).
local LibraryTypes = require("./LibraryTypes")
local callGame = require("./callGame")

local function runGame<A...>(detect: boolean, fn: (A...) -> (), ...: A...): LibraryTypes.Failure?
    local caught = callGame(detect, function(...: A...): boolean
        fn(...)
        return true
    end, ...)
    return if caught.ok then nil else caught.failure
end

return runGame
