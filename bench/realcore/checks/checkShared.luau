-- `shared`: three servers add to one shared counter at once (requirement P6, design 34), each
-- through a record it loaded, A's first write landing while its call raised. The counter must hold
-- every addition that settled done and no more than were made: each is applied once, whichever
-- server wrote and however often it was sent. An addition that did not settle done before the task
-- ended is a doubt, not a failure: its intent stays in the record, for the record's next load.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local function checkShared(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local scenario = CoreRunFormat.SHARED
    local complete = checkScripts(events, scenario, CoreRunFormat.SHARED_ROLES, findings)
    local tried, done = 0, 0
    for _, role in CoreRunFormat.SHARED_ROLES do
        local applied = pickEvents(events, scenario, role, "applied", nil)[1]
        if applied == nil then
            if complete then
                findings.fail(`{role} never said how its additions settled`)
            end
            return
        end
        local fields = applied.fields
        if fields.loaded == false then
            findings.doubt(`{role} could not load the record it writes through`)
        end
        tried += numberOf(fields, "tried") or 0
        done += numberOf(fields, "done") or 0
        if (numberOf(fields, "done") or 0) < (numberOf(fields, "tried") or 0) then
            findings.doubt(`{role}: not every addition settled done ({textOf(fields, "reasons")})`)
        end
        if role == "A" then
            findings.measure("raisedAfterLanding", numberOf(fields, "raised") or 0)
        end
    end
    findings.measure("sharedAdditions", done)
    local counted = pickEvents(events, scenario, "C", "count", nil)[1]
    if counted == nil then
        findings.doubt("C never read the counter")
        return
    elseif counted.fields.ok ~= true then
        findings.fail(`the read of the counter was refused: {textOf(counted.fields, "reason")}`)
        return
    end
    local count = numberOf(counted.fields, "count") or 0
    findings.measure("sharedCount", count)
    if count < done then
        findings.fail(`the counter holds {count}, but {done} additions settled done: one was lost`)
    elseif count > tried then
        findings.fail(`the counter holds {count}, but only {tried} additions were made: one was applied twice`)
    end
end

return checkShared
