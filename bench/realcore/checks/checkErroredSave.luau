-- `erroredSave`: a save whose call raises after the write landed. The core must answer
-- `Unknown`, then recognise that very revision as saved at its next write, through `lastSession`
-- in the key. The release is made to raise the same way: it must still be reported saved, and
-- the second server must find the record free, with everything in it.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local SessionFormat = require("../../../src/core/session/SessionFormat")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "erroredSave"

local function checkErroredSave(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A", "B" }, findings)
    local first = CoreRunFormat.ERRORED_FIRST_COINS
    local both = first + CoreRunFormat.ERRORED_SECOND_COINS

    local saves = pickEvents(events, SCENARIO, "A", "save", nil)
    local errored, second = saves[1], if #saves > 1 then saves[#saves] else nil
    if #saves > 2 then
        findings.note(`the save after the error took {#saves - 1} tries: a cancel on a cached value is tried again`)
    end
    if errored == nil then
        if complete then
            findings.fail("the first server never saved")
        end
        return
    end
    if errored.fields.outcome == "Saved" then
        findings.doubt("the save that was to raise answered Saved: the error was not injected")
    elseif errored.fields.outcome ~= "Unknown" then
        findings.fail(`the save that landed and raised answered {textOf(errored.fields, "outcome")}, not Unknown`)
    end
    if errored.fields.exitsOpen == true then
        findings.fail("the exits were open right after a save of unknown outcome")
    end

    local unknown: number? = nil
    for _, signal in pickEvents(events, SCENARIO, "A", "signal.saved", nil) do
        if unknown == nil and signal.fields.value == "Unknown" then
            unknown = numberOf(signal.fields, "revision")
        end
    end
    local resolved: string? = nil
    for _, signal in pickEvents(events, SCENARIO, "A", "signal.saveResolved", nil) do
        if unknown ~= nil and numberOf(signal.fields, "revision") == unknown then
            resolved = textOf(signal.fields, "value")
        end
    end
    if unknown ~= nil and resolved == nil then
        findings.fail(`revision {unknown} landed and raised, and was never resolved`)
    elseif unknown ~= nil and resolved ~= "Saved" then
        findings.fail(`revision {unknown} landed and raised, and was resolved as {tostring(resolved)}, not Saved`)
    end

    for _, snapshot in pickEvents(events, SCENARIO, "A", "snapshot", nil) do
        local fields = snapshot.fields
        local label, coins = textOf(fields, "label"), numberOf(fields, "coins")
        if fields.readable ~= true then
            findings.doubt(`the key could not be read at "{label}"`)
        elseif label == "errored" and coins ~= first then
            findings.fail(`the write that raised is not in the key: {textOf(fields, "coins")} coins, expected {first}`)
        elseif label == "resolved" and coins ~= both then
            findings.fail(`after the next save the key holds {textOf(fields, "coins")} coins, expected {both}`)
        elseif label == "released" and (fields.owner ~= nil or coins ~= both) then
            findings.fail(
                `after the release that raised, the key holds {textOf(fields, "coins")} coins`
                    .. ` and the owner {textOf(fields, "owner")}: expected {both} and none`
            )
        end
    end
    if second ~= nil and second.fields.outcome ~= "Saved" then
        findings.fail(`the save after the error answered {textOf(second.fields, "outcome")}`)
    end

    local released = pickEvents(events, SCENARIO, "A", "release", nil)[1]
    local injected = pickEvents(events, SCENARIO, "A", "injected", nil)[1]
    if released ~= nil and released.fields.outcome ~= "Saved" then
        findings.fail(`the release that landed and raised answered {textOf(released.fields, "outcome")}, not Saved`)
    end
    if injected ~= nil and numberOf(injected.fields, "raised") ~= 2 then
        findings.doubt(`{textOf(injected.fields, "raised")} calls raised after landing, 2 were planned`)
    end

    local loaded = pickEvents(events, SCENARIO, "B", "load", nil)[1]
    if loaded == nil then
        if complete then
            findings.fail("the second server never loaded the record")
        end
        return
    end
    local seconds = numberOf(loaded.fields, "seconds") or 0
    findings.measure("secondLoadSeconds", seconds)
    if loaded.fields.ok ~= true then
        findings.fail(`the load of the second server was refused: {textOf(loaded.fields, "reason")}`)
    elseif numberOf(loaded.fields, "coins") ~= both then
        findings.fail(`the second server read {textOf(loaded.fields, "coins")} coins, expected {both}`)
    elseif seconds >= SessionFormat.LEASE_SECONDS then
        findings.fail(`the second load took {seconds} s: the release that landed left the record held`)
    end
end

return checkErroredSave
