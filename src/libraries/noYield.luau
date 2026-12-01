-- Runs a function that must not yield and gives back what it returned, as the owner's games do
-- around a handler that must finish in one go (a developer product, a save hook): the function
-- runs in a coroutine of its own, and when it yields, its thread is closed, so the rest of it never
-- runs, and `noYield` raises "Yielding is not allowed" with the stack of the place it yielded. What
-- the function raises is raised again with its stack. The answer of `callGame`, raised: the
-- library's own calls keep the failure as a value instead (requirement A12).
local LibraryTypes = require("./LibraryTypes")
local callGame = require("./callGame")

local function noYield<T..., A...>(fn: (A...) -> T..., ...: A...): T...
    local function settle(failure: LibraryTypes.Failure?, ...: T...): T...
        if failure == nil then
            return ...
        elseif failure.kind == "Yielded" then
            error(`Yielding is not allowed: {failure.traceback}`, 0)
        end
        error(failure.traceback, 0)
    end
    return settle(callGame(true, fn, ...))
end

return noYield
