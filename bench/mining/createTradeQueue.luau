-- The trades of one server, one at a time: a game that runs its commits and the trades of its
-- players in turn never refuses its own trade as `Busy` on a record another of its trades holds.
-- Returns `run`, which waits for its turn, runs `job` and returns once it is done. Yields.
local safeRun = require("../../src/libraries/safeRun")

local function createTradeQueue(sleep: (seconds: number) -> ()): (job: () -> ()) -> ()
    local busy = false
    return function(job: () -> ())
        while busy do
            sleep(0.05)
        end
        busy = true
        local thrown = safeRun(job)
        busy = false
        if thrown ~= nil then
            error(thrown.traceback, 0)
        end
    end
end

return createTradeQueue
