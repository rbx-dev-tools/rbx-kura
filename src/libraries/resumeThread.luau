-- The thread form of `task.spawn` for an engine that is not Roblox's (the memory world, the
-- bench, a spec): resumes a parked thread at once with `arrived`, and sends what it raises to
-- `raise`, with the stack of the thread. On Roblox the port calls `task.spawn(thread, arrived)`
-- itself, so that the engine is the one that resumes the thread and sees it end (E12); nothing of
-- the library that runs in a game calls this function.
local function resumeThread(waiter: thread, arrived: boolean, raise: (message: string) -> ())
    local ok, problem = coroutine.resume(waiter, arrived)
    if not ok then
        raise(debug.traceback(waiter, tostring(problem)))
    end
end

return resumeThread
