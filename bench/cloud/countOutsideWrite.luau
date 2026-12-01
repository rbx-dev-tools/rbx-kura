-- Makes one write from outside the server and counts it in `stats`: sent, and failed when the
-- service refused it or the write raised. A write that raised must not end the writer's thread (the
-- run would wait for it for ever, its stores never deleted), and must not vanish either: the first
-- error raised is kept with the stack where it was raised, for the report.
local CloudTypes = require("./CloudTypes")
local traceProblem = require("../../src/libraries/traceProblem")

local function countOutsideWrite(stats: CloudTypes.OutsideStats, write: () -> boolean)
    local took = false
    local problem: string? = nil
    xpcall(function()
        took = write()
    end, function(raised: unknown)
        problem = traceProblem(raised)
    end)
    stats.sent += 1
    if took then
        return
    end
    stats.failed += 1
    if stats.firstProblem == nil then
        stats.firstProblem = problem
    end
end

return countOutsideWrite
