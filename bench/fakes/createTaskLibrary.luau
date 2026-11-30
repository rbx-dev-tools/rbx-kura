-- Roblox's `task` library for one server, over the scheduler.
--
-- The engine's rules are kept: `task.spawn` runs a function or a thread at once, up to its first
-- yield; `task.defer` and `task.delay` run it later; `task.wait` waits at least one frame;
-- `task.cancel` stops a thread for good. Durations are in the server's own time.
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")

-- What library code hands to `task` is a function or a thread with any arguments: the library is
-- untyped third-party code, so these values are `any` here.
local function createTaskLibrary(
    scheduler: SimTypes.Scheduler,
    server: string,
    clock: SimTypes.Clock
): { [string]: any }
    local function threadOf(target: any): thread
        return if type(target) == "thread" then target else coroutine.create(target)
    end

    local function wait(seconds: number?): number
        local asked = math.max(seconds or 0, SimFormat.FRAME_SECONDS)
        local slept = scheduler.sleep(clock.trueSeconds(asked))
        return slept / clock.trueSeconds(1)
    end

    return {
        wait = wait,
        spawn = function(target: any, ...: any): thread
            local co = threadOf(target)
            local ok, message = coroutine.resume(co, ...)
            if not ok then
                table.insert(scheduler.failures, {
                    at = scheduler.now(),
                    owner = server,
                    message = debug.traceback(co, tostring(message)),
                })
            end
            return co
        end,
        defer = function(target: any, ...: any): thread
            local co = threadOf(target)
            scheduler.schedule(server, 0, co, ...)
            return co
        end,
        delay = function(seconds: number, target: any, ...: any): thread
            local co = threadOf(target)
            scheduler.schedule(server, clock.trueSeconds(math.max(seconds, SimFormat.FRAME_SECONDS)), co, ...)
            return co
        end,
        cancel = function(co: thread)
            scheduler.cancel(co)
            if coroutine.status(co) == "suspended" then
                coroutine.close(co)
            end
        end,
    }
end

return createTaskLibrary
