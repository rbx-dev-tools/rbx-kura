-- Whether each of the given roles played its part of a scenario to the end. A role that never
-- reached it, skipped it for lack of time or did not finish leaves the scenario undecided; a part
-- that threw fails it, with what it threw. Returns true when every part ended well.
local CoreRunTypes = require("../CoreRunTypes")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local function checkScripts(
    events: { CoreRunTypes.Event },
    scenario: string,
    roles: { string },
    findings: CoreRunTypes.Findings
): boolean
    local complete = true
    for _, role in roles do
        local skipped = pickEvents(events, scenario, role, "skipped", nil)[1]
        local began = pickEvents(events, scenario, role, "begin", nil)[1]
        local ended = pickEvents(events, scenario, role, "end", nil)[1]
        if skipped ~= nil then
            complete = false
            local left = numberOf(skipped.fields, "left") or 0
            findings.doubt(`{role} skipped its part: {left} s were left of its task`)
        elseif began == nil then
            complete = false
            findings.doubt(`{role} never reached its part: its task did not get that far, or sent nothing`)
        elseif ended == nil then
            complete = false
            findings.doubt(`{role} began its part and did not finish it`)
        elseif ended.fields.ok ~= true then
            complete = false
            findings.fail(`the part of {role} threw: {textOf(ended.fields, "problem")}`)
        end
    end
    return complete
end

return checkScripts
