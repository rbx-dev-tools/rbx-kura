-- Cancels a thread with the engine's `task.cancel`, when it can be: a thread that is running, or
-- that resumed the one running now, cannot be cancelled (the engine raises), and a dead thread has
-- nothing left to cancel. Guards as the owner's `cancelThread` of voxel-engine do. Used by the
-- port of `task.delay`, so a timer cancelled early frees its thread at once instead of keeping it
-- until it expires.
local function cancelThread(cancel: (thread: thread) -> (), thread: thread)
    if coroutine.status(thread) == "suspended" then
        cancel(thread)
    end
end

return cancelThread
