-- `renewals` (requirement E10): each role holds a few records of its own through several renewal
-- periods. Between the "start" and the "end" samples of a role, every save the core announced for
-- those records is a renewal with nothing changed. One that did not answer `Saved` fails the
-- scenario: on a server with no fault injected, that is a throttle code or an outage. The rest is
-- measured: the renewals per record and per minute, what the budget of the server read at its
-- lowest, and how it moved over the hold. The budget refills while it is read, so the change is
-- what the refill left after the renewals drew on it (requirements, section 0).
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = CoreRunFormat.RENEWALS

local function checkRenewals(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    checkScripts(events, SCENARIO, CoreRunFormat.ROLES, findings)
    local renewals, minutes, records = 0, 0, 0
    for _, role in CoreRunFormat.ROLES do
        local samples = pickEvents(events, SCENARIO, role, "budget", nil)
        local first: CoreRunTypes.Event? = nil
        local last: CoreRunTypes.Event? = nil
        local lowest: number? = nil
        for _, sample in samples do
            local label = textOf(sample.fields, "label")
            if label == "start" then
                first = sample
            elseif label == "end" then
                last = sample
            end
            local update = numberOf(sample.fields, "UpdateAsync")
            if update ~= nil and label ~= "before" then
                lowest = math.min(lowest or update, update)
            end
        end
        -- Read once into locals: one solver does not keep what the loop above assigned as non-nil.
        local start, stop = first, last
        if start == nil or stop == nil then
            continue
        end
        local held = numberOf(start.fields, "held") or 0
        if held < CoreRunFormat.RENEWAL_RECORDS then
            findings.fail(`{role} held {held} of its {CoreRunFormat.RENEWAL_RECORDS} records`)
        end
        local saved = 0
        for _, signal in pickEvents(events, SCENARIO, role, "signal.saved", nil) do
            if signal.n > start.n and signal.n < stop.n then
                if signal.fields.value == "Saved" then
                    saved += 1
                else
                    findings.fail(
                        `a renewal of {role} answered {textOf(signal.fields, "value")}: throttled, or the service failed`
                    )
                end
            end
        end
        local seconds = stop.t - start.t
        renewals += saved
        minutes += seconds / 60
        records += held
        if held > 0 and seconds > 0 then
            findings.measure(`renewalsPerRecordPerMinute{role}`, saved / held / (seconds / 60))
        end
        local before, after = numberOf(start.fields, "UpdateAsync"), numberOf(stop.fields, "UpdateAsync")
        if before ~= nil and after ~= nil and lowest ~= nil then
            findings.measure(`updateBudgetLowest{role}`, lowest)
            findings.measure(`updateBudgetChange{role}`, after - before)
            if lowest < 1 then
                findings.fail(`the UpdateAsync budget of {role} was empty while it only held its records`)
            end
        else
            findings.note(`{role} could not read its request budgets`)
        end
    end
    if minutes > 0 then
        -- Against what the experience may write each minute with no player connected.
        findings.measure("renewalsPerMinuteAllServers", renewals / (minutes / #CoreRunFormat.ROLES))
        findings.measure("recordsHeld", records)
    end
end

return checkRenewals
