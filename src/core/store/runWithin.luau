-- `host.within` (design 11.1, 11.2): runs `run` with every operation and update it applies in its
-- thread counted as coming from `origin`, through the yield check, and says how it failed and
-- whether it kept a change in the memory of a session. `settle` then runs with that answer, and
-- every save asked meanwhile waits until it returned (`awaitWithin`): what `settle` adds to memory
-- (the purchase id of a grant) leaves in the same write as what `run` changed.
local KuraTypes = require("../../KuraTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("../session/SessionTypes")
local callGame = require("../../libraries/callGame")
local safeCall = require("../../libraries/safeCall")
local withinRuns = require("./withinRuns")

local function runWithin(
    context: SessionTypes.Context,
    origin: KuraTypes.Origin,
    run: () -> (),
    settle: ((failure: LibraryTypes.Failure?, moved: boolean) -> ())?
): (LibraryTypes.Failure?, boolean)
    context.withins += 1
    -- Always through the yield check: a grant must not yield before its receipt is kept. The run
    -- has a thread of its own, where its origin is looked up.
    local inner: thread? = nil
    local failure = callGame(true, function()
        local thread = coroutine.running()
        inner = thread
        context.origins[thread] = origin
        context.moved[thread] = false
        withinRuns[thread] = context
        run()
    end)
    local moved = false
    local thread = inner
    if thread ~= nil then
        moved = context.moved[thread] == true
        context.origins[thread] = nil
        context.moved[thread] = nil
        withinRuns[thread] = nil
    end
    -- `settle` is library code; should it raise, the saves are still let go before the error.
    local broken: LibraryTypes.Failure? = if settle ~= nil then safeCall(settle, failure, moved) else nil
    context.withins -= 1
    if context.withins == 0 then
        local waiters = context.withinWaiters
        context.withinWaiters = {}
        for _, waiter in waiters do
            if coroutine.status(waiter) == "suspended" then
                context.services.tasks.resume(waiter, true)
            end
        end
    end
    if broken ~= nil then
        error(broken.traceback, 0)
    end
    return failure, moved
end

return runWithin
