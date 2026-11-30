-- Puts a run together: the task, the records it sent, the same cases on the fake, the outside
-- writes and the cleanup. The run is good when the task reached its end, every case that ran agrees
-- with the fake and passes, and its stores were deleted: none left behind, and at least one found
-- when the task reported anything, since a task that ran wrote to them. A measurement never fails
-- a run.
local CloudTypes = require("./CloudTypes")
local RealTypes = require("../conformance/real/RealTypes")
local compareResults = require("./compareResults")

local function buildReport(
    runId: string,
    names: { string },
    run: CloudTypes.TaskRun,
    output: CloudTypes.Output,
    fake: { CloudTypes.FakeResult },
    outside: CloudTypes.OutsideStats,
    cleanup: CloudTypes.Cleanup,
    simulated: boolean
): CloudTypes.Report
    local rows = compareResults(names, output.cases, fake)
    local wrote = #output.cases + #output.measures > 0
    local cleaned = simulated or (#cleanup.failed == 0 and (#cleanup.deleted > 0 or not wrote))
    local ok = run.state == "COMPLETE" and output.done and cleaned
    for _, row in rows do
        if row.verdict ~= "pass" and row.verdict ~= "skipped" then
            ok = false
        end
    end

    local errors: { RealTypes.SeenError } = {}
    local seen: { [string]: boolean } = {}
    for _, case in output.cases do
        for _, raised in case.errors do
            local id = `{raised.op}\n{raised.message}`
            if not seen[id] then
                seen[id] = true
                table.insert(errors, raised)
            end
        end
    end

    return {
        runId = runId,
        simulated = simulated,
        ok = ok,
        taskState = run.state,
        taskError = run.error,
        taskSeconds = run.seconds,
        rows = rows,
        measures = output.measures,
        notes = output.notes,
        errors = errors,
        unreadable = output.unreadable,
        outside = outside,
        cleanup = cleanup,
    }
end

return buildReport
