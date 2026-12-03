-- `support`: restore and erasure on real servers (requirements X2, X5). While E holds the record,
-- a restore and an erasure asked by F, a second server, are refused with `Held`, and E still saves
-- it. A restore is refused with `Held` while the instance holds the record; the versions of the
-- key list at least one; a restore of the released record to now lands, and the key then holds the
-- coins saved, with no owner; the erasure answers ok and leaves the key empty; a restore of the
-- erased key is refused with `Erased`. What restore offers on the service, one version per UTC
-- hour, is in section 0.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "support"

local function checkSupport(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local holderComplete = checkScripts(events, SCENARIO, { "E" }, findings)
    local takerComplete = checkScripts(events, SCENARIO, { "F" }, findings)
    local function step(role: string, name: string): CoreRunTypes.Fields?
        local event = pickEvents(events, SCENARIO, role, name, nil)[1]
        if event == nil then
            if (role == "E" and holderComplete) or (role == "F" and takerComplete) then
                findings.fail(`the tool never reached "{name}"`)
            end
            return nil
        end
        findings.measure(`{name}Seconds`, numberOf(event.fields, "seconds") or 0)
        return event.fields
    end
    local function refused(role: string, name: string, reason: string)
        local fields = step(role, name)
        if fields ~= nil and (fields.ok == true or fields.reason ~= reason) then
            findings.fail(`{name} answered {textOf(fields, "reason")}, not {reason}`)
        end
    end

    local met = pickEvents(events, SCENARIO, "E", "met", nil)[1]
    if met ~= nil and met.fields.met == true then
        refused("F", "takerRestore", "Held")
        refused("F", "takerErase", "Held")
    elseif met ~= nil then
        findings.doubt("the second server did not ask while the first held the record")
    end
    local kept = step("E", "stillHeld")
    if kept ~= nil and kept.ok ~= true then
        findings.fail(`the holder could not save after the second server asked: {textOf(kept, "reason")}`)
    end

    refused("E", "restoreHeld", "Held")
    local listed = step("E", "listed")
    if listed ~= nil and (listed.ok ~= true or (numberOf(listed, "count") or 0) < 1) then
        findings.fail(`the versions were not listed: {textOf(listed, "reason")}, {textOf(listed, "count")} versions`)
    end
    local restored = step("E", "restored")
    if restored ~= nil and restored.ok ~= true then
        findings.fail(`the restore of the released record was refused: {textOf(restored, "reason")}`)
    end
    local erased = step("E", "erased")
    if erased ~= nil and erased.ok ~= true then
        findings.fail(`the erasure was refused: {textOf(erased, "reason")}`)
    end
    refused("E", "restoreErased", "Erased")

    for _, snapshot in pickEvents(events, SCENARIO, "E", "snapshot", nil) do
        local fields = snapshot.fields
        local label = textOf(fields, "label")
        if label == "restored" and restored ~= nil and restored.ok == true then
            if fields.readable ~= true then
                findings.doubt("the key could not be read after the restore")
            elseif numberOf(fields, "coins") ~= CoreRunFormat.SUPPORT_COINS or fields.owner ~= nil then
                findings.fail(
                    `after the restore the key holds {textOf(fields, "coins")} coins and the owner`
                        .. ` {textOf(fields, "owner")}: expected {CoreRunFormat.SUPPORT_COINS} and none`
                )
            end
        elseif label == "erased" and erased ~= nil and erased.ok == true and fields.present == true then
            findings.fail("the key still holds a value after the erasure")
        end
    end
end

return checkSupport
