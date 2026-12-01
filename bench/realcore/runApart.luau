-- Runs `play` in a thread of its own and waits for it with the wait of the engine, then returns
-- what it returned, or raises what it raised.
--
-- The thread that calls this only ever yields in `tasks.wait`, so the engine is always the one
-- that resumes it, and it sees it return whatever the role ends on. It was the fix of the suite
-- when a gate of the core woke its waiters with `coroutine.resume` from the thread that opened it:
-- the main thread of a task that ended on such a wait returned into that `coroutine.resume`, the
-- engine never learned that the script had ended, and the task ran until its timeout
-- (docs/bench.md, "First results"). The gate now wakes its waiters through the tasks port
-- (requirement E12), which the role played without this function checks (`runRole`).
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
