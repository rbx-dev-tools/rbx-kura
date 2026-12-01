-- `leaseUnconfirmed`: value cannot move while the lease of the server is not confirmed. After
-- an acquisition that landed and raised, the adopted session has no lease: every look at the
-- `canMoveValue` must answer false until its first save is confirmed, and true after. A save that
-- fails must close them again, and the next one that lands open them.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "leaseUnconfirmed"

local function checkLeaseUnconfirmed(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A" }, findings)
    local adopted = pickEvents(events, SCENARIO, "A", "adopted", nil)[1]
    local confirmed = pickEvents(events, SCENARIO, "A", "confirmed", nil)[1]
    if adopted == nil or confirmed == nil then
        if complete then
            findings.fail("the server never held the record")
        end
        return
    end

    if numberOf(adopted.fields, "raised") ~= 1 then
        findings.doubt("the acquisition did not raise after landing: the session was not adopted")
    end
    if adopted.fields.canMoveValue == true then
        findings.fail("value could move right after an adopted acquisition, before any save confirmed the lease")
    end
    local open, closed = numberOf(confirmed.fields, "looksOpen") or 0, numberOf(confirmed.fields, "looksClosed") or 0
    findings.measure("looksClosed", closed)
    findings.measure("unconfirmedSeconds", closed * CoreRunFormat.SAMPLE_SECONDS)
    if open > 0 then
        findings.fail(`value was found free to move {open} time(s) before the lease was confirmed`)
    elseif closed == 0 then
        findings.doubt("`canMoveValue` was never asked before the lease was confirmed")
    end
    if confirmed.fields.saved ~= true then
        findings.doubt("the save that confirms the lease never answered Saved")
    elseif confirmed.fields.canMoveValue ~= true then
        findings.fail("value still could not move after the save that confirmed the lease")
    end

    local saves = pickEvents(events, SCENARIO, "A", "save", nil)
    local failed, landed = saves[1], if #saves > 1 then saves[#saves] else nil
    if failed ~= nil then
        if failed.fields.outcome == "Saved" then
            findings.doubt("the save of the cut-off server answered Saved: the cut was not injected")
        elseif failed.fields.canMoveValue == true then
            findings.fail(`value could move after a save that answered {textOf(failed.fields, "outcome")}`)
        end
    end
    if landed ~= nil then
        if landed.fields.outcome ~= "Saved" then
            findings.fail(`the save after the cut answered {textOf(landed.fields, "outcome")}`)
        elseif landed.fields.canMoveValue ~= true then
            findings.fail("value still could not move after a save that landed")
        end
    end
end

return checkLeaseUnconfirmed
