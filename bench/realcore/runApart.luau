-- Runs `play` in a thread of its own and waits for it with the wait of the engine, then returns
-- what it returned, or raises what it raised.
--
-- The thread that calls this only ever yields in `tasks.wait`, so the engine is always the one
-- that resumes it, and it sees it return. Without this, the main thread of a Luau execution task
-- that waits on the core is resumed by the core itself: a gate of the core wakes its waiters with
-- `coroutine.resume`, from the thread that opens it. When such a thread returns, its results go
-- to that `coroutine.resume`, not to the engine, which then never learns that the script ended.
-- On Roblox the task then runs until its timeout (docs/bench.md, "First results").
local ServiceTypes = require("../../src/core/services/ServiceTypes")

local function runApart(tasks: ServiceTypes.Tasks, pollSeconds: number, play: () -> string): string
    local finished = false
    local result = ""
    local problem: unknown = nil
    tasks.spawn(function()
        local ok = xpcall(function()
            result = play()
        end, function(raised: unknown)
            problem = raised
        end)
        if not ok and problem == nil then
            problem = "the role raised nil"
        end
        finished = true
    end)
    while not finished do
        tasks.wait(pollSeconds)
    end
    if problem ~= nil then
        error(problem, 0)
    end
    return result
end

return runApart
