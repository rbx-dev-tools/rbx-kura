-- Puts a run of the core suite together: its tasks, what the judge made of their events, and
-- the cleanup. The run is good when every task reached its end, no scenario failed, the library
-- reported no defect and the stores were deleted: none left behind, and at least one found when
-- the tasks sent anything, since a task that ran wrote to them. A scenario that could not be
-- decided is shown as such and does not fail the run.
local CloudTypes = require("./CloudTypes")
local CoreRunTypes = require("../realcore/CoreRunTypes")
local judgeRun = require("../realcore/judgeRun")

local function buildCoreReport(
    runId: string,
    tasks: { CloudTypes.CoreTask },
    events: { CoreRunTypes.Event },
    unreadable: number,
    cleanup: CloudTypes.Cleanup,
    simulated: boolean
): CloudTypes.CoreReport
    local judgement = judgeRun(events)
    local cleaned = simulated or (#cleanup.failed == 0 and (#cleanup.deleted > 0 or #events == 0))
    local ok = cleaned and #judgement.defects == 0
    for _, task in tasks do
        if task.state ~= "COMPLETE" or table.find(judgement.done, task.role) == nil then
            ok = false
        end
    end
    for _, report in judgement.reports do
        if report.verdict == "fail" then
            ok = false
        end
    end
    return {
        runId = runId,
        simulated = simulated,
        ok = ok,
        tasks = tasks,
        judgement = judgement,
        unreadable = unreadable,
        cleanup = cleanup,
    }
end

return buildCoreReport
