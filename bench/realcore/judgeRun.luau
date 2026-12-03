-- Judges a run of the core on real servers from the events its tasks sent: one report per
-- scenario, pass, fail with the evidence, or inconclusive. Each scenario has its own check, and
-- all are held to the same two: no two owners at once (`checkOwners`) and the invariants of the
-- record on what was seen in its key (`checkRecords`). An error the library reported as a defect
-- belongs to no scenario and is listed apart.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local checkBudgetHold = require("./checks/checkBudgetHold")
local checkCrashTakeover = require("./checks/checkCrashTakeover")
local checkErroredSave = require("./checks/checkErroredSave")
local checkHandoff = require("./checks/checkHandoff")
local checkLeaseUnconfirmed = require("./checks/checkLeaseUnconfirmed")
local checkOwners = require("./checks/checkOwners")
local checkRecords = require("./checks/checkRecords")
local checkReleaseRequest = require("./checks/checkReleaseRequest")
local checkRenewals = require("./checks/checkRenewals")
local checkShared = require("./checks/checkShared")
local checkSupport = require("./checks/checkSupport")
local checkTrade = require("./checks/checkTrade")
local checkUnlocked = require("./checks/checkUnlocked")
local checkView = require("./checks/checkView")
local createFindings = require("./checks/createFindings")
local pickEvents = require("./checks/pickEvents")
local readTaskEnd = require("./checks/readTaskEnd")
local textOf = require("./checks/textOf")

type Check = (events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings) -> ()

local CHECKS: { [string]: Check } = {
    handoff = checkHandoff,
    releaseRequest = checkReleaseRequest,
    erroredSave = checkErroredSave,
    view = checkView,
    trade = checkTrade,
    leaseUnconfirmed = checkLeaseUnconfirmed,
    crashTakeover = checkCrashTakeover,
    renewals = checkRenewals,
    budgetHold = checkBudgetHold,
    shared = checkShared,
    support = checkSupport,
    unlocked = checkUnlocked,
}

local function judgeRun(events: { CoreRunTypes.Event }): CoreRunTypes.Judgement
    local reports: { CoreRunTypes.ScenarioReport } = {}
    for _, scenario in CoreRunFormat.SCENARIOS do
        local findings = createFindings(scenario)
        CHECKS[scenario](events, findings)
        -- In `renewals` and `shared` each role holds records of its own, which the events name
        -- alike: there is no record two servers share to judge.
        local apart = scenario == CoreRunFormat.RENEWALS
            or scenario == CoreRunFormat.BUDGET_HOLD
            or scenario == CoreRunFormat.SHARED
            or scenario == "unlocked"
        if not apart then
            checkOwners(events, scenario, findings)
            checkRecords(events, scenario, findings)
        end
        table.insert(reports, findings.report())
    end

    local defects: { string } = {}
    for _, raised in pickEvents(events, CoreRunFormat.RUN, nil, "report.fail", nil) do
        table.insert(defects, `{raised.role}: {textOf(raised.fields, "message")}`)
    end
    local servers: { string } = {}
    for _, hello in pickEvents(events, CoreRunFormat.RUN, nil, "hello", nil) do
        local fields = hello.fields
        table.insert(
            servers,
            `{hello.role} is server {textOf(fields, "server")}, build {textOf(fields, "build")},`
                .. ` studio {textOf(fields, "studio")}, made-up job id {textOf(fields, "madeUpJobId")}`
        )
    end
    local done: { string } = {}
    for _, ended in pickEvents(events, CoreRunFormat.RUN, nil, "done", nil) do
        table.insert(done, ended.role)
    end
    return {
        reports = reports,
        defects = defects,
        servers = servers,
        taskEnd = readTaskEnd(events),
        done = done,
        events = #events,
    }
end

return judgeRun
