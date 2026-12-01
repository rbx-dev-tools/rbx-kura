-- `releaseRequest`: a second server asks for a record the first holds. The holder must report
-- the request at its next renewal, stop value moving, save and release ("Requested"); the taker
-- must then acquire within a renewal period, a poll and some slack, with everything the holder
-- had in memory, including what it changed after its last save.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local SessionFormat = require("../../../src/core/session/SessionFormat")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "releaseRequest"

local function checkReleaseRequest(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A", "B" }, findings)
    local bound = SessionFormat.RENEW_PERIOD_SECONDS
        + SessionFormat.LOAD_POLL_LAST_SECONDS
        + CoreRunFormat.HANDOVER_SLACK_SECONDS
    local coins = CoreRunFormat.REQUEST_COINS + CoreRunFormat.REQUEST_LATE_COINS

    local loaded = pickEvents(events, SCENARIO, "B", "load", nil)[1]
    local holderEnd = pickEvents(events, SCENARIO, "A", "holderEnd", nil)[1]
    local released = pickEvents(events, SCENARIO, "A", "signal.released", nil)[1]
    if holderEnd ~= nil and holderEnd.fields.released ~= true then
        if loaded == nil then
            findings.doubt("nobody asked the holder for its record while it waited")
        else
            findings.fail("the holder was asked for its record and did not release it in time")
        end
    elseif released ~= nil then
        if released.fields.value ~= "Requested" then
            findings.fail(`the holder released for "{textOf(released.fields, "value")}", not because it was asked`)
        end
        local closedBefore = false
        for _, change in pickEvents(events, SCENARIO, "A", "signal.canMoveValueChanged", nil) do
            if change.fields.value == "closed" and change.n < released.n then
                closedBefore = true
                findings.measure("movesClosedToReleasedSeconds", released.t - change.t)
            end
        end
        if not closedBefore then
            findings.fail("the holder released before value stopped moving")
        end
    elseif complete then
        findings.fail("the holder never said it released")
    end
    if holderEnd ~= nil and holderEnd.fields.released == true and holderEnd.fields.canMoveValue == true then
        findings.fail("value could move on the holder after it released")
    end

    if loaded == nil then
        if complete then
            findings.fail("the taker never loaded the record")
        end
        return
    end
    local fields = loaded.fields
    local seconds = numberOf(fields, "seconds") or 0
    findings.measure("takerLoadSeconds", seconds)
    findings.measure("boundSeconds", bound)
    if fields.ok ~= true then
        findings.fail(`the load of the taker was refused: {textOf(fields, "reason")}`)
        return
    end
    if numberOf(fields, "coins") ~= coins or textOf(fields, "visits") ~= "A" then
        findings.fail(
            `the taker read {textOf(fields, "coins")} coins and visits "{textOf(fields, "visits")}",`
                .. ` expected {coins} and "A": what the holder had in memory did not all arrive`
        )
    end
    if seconds > bound then
        findings.fail(`the taker acquired after {seconds} s, over the bound of {bound} s`)
    end
end

return checkReleaseRequest
