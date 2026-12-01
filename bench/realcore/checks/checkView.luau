-- `view`: a server views a record another server holds (requirement A17). The view must answer
-- that the record exists and is held, with what the holder last saved; a second view at once is
-- answered from what the watcher kept, with no read. What the key holds is judged with every
-- scenario (`checkRecords`), and the watcher never owns it (`checkOwners`).
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "view"

local function checkView(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A", "B" }, findings)
    local viewed = pickEvents(events, SCENARIO, "B", "view", nil)[1]
    if viewed == nil then
        if complete then
            findings.fail("the watcher never viewed the record")
        end
        return
    end
    local fields = viewed.fields
    findings.measure("viewSeconds", numberOf(fields, "seconds") or 0)
    if fields.ok ~= true then
        findings.fail(`the view was refused: {textOf(fields, "reason")}`)
        return
    end
    if fields.exists ~= true or fields.held ~= true then
        findings.fail(
            `the view said exists {textOf(fields, "exists")} and held {textOf(fields, "held")}, expected both true`
        )
    end
    if numberOf(fields, "coins") ~= CoreRunFormat.VIEW_COINS or textOf(fields, "visits") ~= "A" then
        findings.fail(
            `the view read {textOf(fields, "coins")} coins and visits "{textOf(fields, "visits")}",`
                .. ` expected {CoreRunFormat.VIEW_COINS} and "A": what the holder saved`
        )
    end
    local again = pickEvents(events, SCENARIO, "B", "viewAgain", nil)[1]
    if again ~= nil then
        local seconds = numberOf(again.fields, "seconds") or 0
        findings.measure("keptViewSeconds", seconds)
        if again.fields.ok ~= true or numberOf(again.fields, "coins") ~= CoreRunFormat.VIEW_COINS then
            findings.fail("the second view did not answer what the first one read")
        elseif seconds > CoreRunFormat.KEPT_VIEW_SECONDS then
            findings.fail(`the second view took {seconds} s: it was not answered from what was kept`)
        end
    elseif complete then
        findings.fail("the watcher did not view the record a second time")
    end
end

return checkView
