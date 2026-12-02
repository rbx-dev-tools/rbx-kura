-- `unlocked`: two servers load one record of the `unlocked` mode at once (requirement C3). The
-- writer's save must land, the reader's load must not wait for a lease (no owner in the key) and
-- must find what the writer saved, and the key must hold no session. The two checks of every other
-- scenario are left out: an unlocked record has no owner to judge.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "unlocked"

local function checkUnlocked(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A", "B" }, findings)
    local saved = pickEvents(events, SCENARIO, "A", "save", nil)[1]
    if saved ~= nil and textOf(saved.fields, "outcome") ~= "Saved" then
        findings.fail(`the writer's save answered {textOf(saved.fields, "outcome")}`)
    end
    local snapshot = pickEvents(events, SCENARIO, "A", "snapshot", nil)[1]
    if snapshot ~= nil and snapshot.fields.owner ~= nil then
        findings.fail(`the key names an owner, {textOf(snapshot.fields, "owner")}: an unlocked record has none`)
    end
    local read = pickEvents(events, SCENARIO, "B", "read", nil)[1]
    if read == nil then
        if complete then
            findings.fail("the reader never loaded the record")
        end
        return
    end
    local seconds = numberOf(read.fields, "seconds") or 0
    findings.measure("unlockedLoadSeconds", seconds)
    if read.fields.ok ~= true then
        findings.fail("the reader's load was refused while the writer had it loaded")
    elseif seconds > CoreRunFormat.UNLOCKED_LOAD_SECONDS then
        findings.fail(`the reader's load took {seconds} s: it waited, as for an owner`)
    elseif numberOf(read.fields, "volume") ~= CoreRunFormat.UNLOCKED_VOLUME or textOf(read.fields, "by") ~= "A" then
        findings.fail(
            `the reader found volume {textOf(read.fields, "volume")} by "{textOf(read.fields, "by")}",`
                .. ` expected {CoreRunFormat.UNLOCKED_VOLUME} by "A": what the writer saved`
        )
    end
end

return checkUnlocked
