-- `handoff`: one server loads, updates, saves and releases; a second then loads and sees the
-- data. Both records of the scenario are judged, the player one and the world one. The second
-- load must find the record free: a load that waits a whole lease found it held.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local SessionFormat = require("../../../src/core/session/SessionFormat")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "handoff"

local function checkHandoff(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A", "B" }, findings)
    local expected: { [string]: number } = { player = CoreRunFormat.HANDOFF_COINS, world = CoreRunFormat.WORLD_COINS }

    local saves = pickEvents(events, SCENARIO, "A", "save", "player")
    local saved = saves[#saves]
    if saved ~= nil and saved.fields.outcome ~= "Saved" then
        findings.fail(`the save of the first server answered {textOf(saved.fields, "outcome")}`)
    end
    for _, record in { "player", "world" } do
        local released = pickEvents(events, SCENARIO, "A", "release", record)[1]
        if released == nil then
            if complete then
                findings.fail(`the first server never released the {record} record`)
            end
        elseif released.fields.outcome ~= "Saved" then
            findings.fail(`the release of the {record} record answered {textOf(released.fields, "outcome")}`)
        end

        local loaded = pickEvents(events, SCENARIO, "B", "load", record)[1]
        if loaded == nil then
            if complete then
                findings.fail(`the second server never loaded the {record} record`)
            end
            continue
        end
        local fields = loaded.fields
        local seconds = numberOf(fields, "seconds") or 0
        findings.measure(`{record}SecondLoadSeconds`, seconds)
        if fields.ok ~= true then
            findings.fail(`the second load of the {record} record was refused: {textOf(fields, "reason")}`)
        elseif numberOf(fields, "coins") ~= expected[record] or textOf(fields, "visits") ~= "A" then
            findings.fail(
                `the second server read {textOf(fields, "coins")} coins and visits "{textOf(fields, "visits")}"`
                    .. ` in the {record} record, expected {expected[record]} and "A"`
            )
        elseif seconds >= SessionFormat.LEASE_SECONDS then
            findings.fail(`the second load of the released {record} record took {seconds} s: it waited for a holder`)
        elseif seconds > CoreRunFormat.FREE_LOAD_SECONDS then
            findings.note(`the second load of the {record} record took {seconds} s`)
        end
    end
    local first = pickEvents(events, SCENARIO, "A", "load", "player")[1]
    if first ~= nil then
        findings.measure("firstLoadSeconds", numberOf(first.fields, "seconds") or 0)
    end
end

return checkHandoff
