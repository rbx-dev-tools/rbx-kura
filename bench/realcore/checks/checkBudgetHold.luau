-- `budgetHold` (requirement E3): one role holds records for the length of a task with the budget
-- port of its server given to the core and a reserve of `BUDGET_RESERVE`. A task has no player,
-- so the allowance is a tenth of the base of the experience, under what the renewals of its
-- records take: every renewal must be stretched, none may be lost, and no budget of the
-- server may run empty. What is measured goes to section 0 of the requirements: the saves per
-- record and per minute, the longest time a record went without a save (from the start, between
-- two saves, or from its last save to the end) against the stretch, the lowest reading of each
-- budget, and how many times a save waited.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local SessionFormat = require("../../../src/core/session/SessionFormat")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = CoreRunFormat.BUDGET_HOLD
-- What a save may be late on its stretch: the round trip of the call before it.
local LATE_SECONDS = 3

local function checkBudgetHold(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    for role in CoreRunFormat.BUDGET_ROLES do
        if not checkScripts(events, SCENARIO, { role }, findings) then
            continue
        end
        local first: CoreRunTypes.Event? = nil
        local last: CoreRunTypes.Event? = nil
        local lowest: { [string]: number } = {}
        for _, sample in pickEvents(events, SCENARIO, role, "budget", nil) do
            local label = textOf(sample.fields, "label")
            if label == "start" then
                first = sample
            elseif label == "end" then
                last = sample
            end
            for _, requestType in { "UpdateAsync", "SetIncrementAsync", "GetAsync" } do
                local left = numberOf(sample.fields, requestType)
                if left ~= nil and label ~= "before" then
                    lowest[requestType] = math.min(lowest[requestType] or left, left)
                end
            end
        end
        local start, stop = first, last
        if start == nil or stop == nil then
            findings.doubt(`{role} sent no budget reading at the start or at the end`)
            continue
        end
        local held = numberOf(start.fields, "held") or 0
        if held < CoreRunFormat.BUDGET_RECORDS then
            findings.fail(`{role} held {held} of its {CoreRunFormat.BUDGET_RECORDS} records`)
        end
        local saved, longest = 0, 0
        -- When each record was last saved; the span starts as its first "save".
        local lastSave: { [string]: number } = {}
        for _, signal in pickEvents(events, SCENARIO, role, "signal.saved", nil) do
            if signal.n > start.n and signal.n < stop.n then
                if signal.fields.value ~= "Saved" then
                    findings.fail(`a save of {role} answered {textOf(signal.fields, "value")} under the budget`)
                    continue
                end
                saved += 1
                local record = textOf(signal.fields, "id")
                longest = math.max(longest, signal.t - (lastSave[record] or start.t))
                lastSave[record] = signal.t
            end
        end
        -- A record that stops saving gives no gap between two saves: the span from its last save
        -- to the end counts too, and a record never saved in the span fails on its own.
        local records = 0
        for _, at in lastSave do
            records += 1
            longest = math.max(longest, stop.t - at)
        end
        if records < held then
            findings.fail(`{held - records} of the {held} records of {role} were never saved while it held them`)
        end
        local seconds = stop.t - start.t
        if held > 0 and seconds > 0 then
            findings.measure("savesPerRecordPerMinute", saved / held / (seconds / 60))
            findings.measure("longestSecondsBetweenSaves", longest)
        end
        if longest > SessionFormat.RENEW_STRETCH_SECONDS + LATE_SECONDS then
            findings.fail(`a record of {role} went {longest} s without a save: past the stretch its lease allows`)
        end
        local waits = 0
        for _, counted in pickEvents(events, CoreRunFormat.RUN, role, "report.count", nil) do
            if counted.fields.name == "budget.deferred" then
                waits += numberOf(counted.fields, "amount") or 0
            elseif counted.fields.name == "budget.throttled.server" then
                findings.fail(`{role} met a throttle code of the server`)
            elseif counted.fields.name == "budget.throttled.experience" then
                findings.fail(`{role} met a throttle code of the experience`)
            end
        end
        findings.measure("savesThatWaited", waits)
        if waits == 0 then
            findings.fail(
                `no save of {role} waited: the core did not hold its renewals to the allowance its reserve leaves`
            )
        end
        if next(lowest) == nil then
            findings.note(`{role} could not read its request budgets`)
        end
        for requestType, left in lowest do
            findings.measure(`lowest{requestType}Budget`, left)
            if left < 1 then
                findings.fail(`the {requestType} budget of {role} was empty while it only held its records`)
            end
        end
    end
end

return checkBudgetHold
