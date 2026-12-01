-- `crashTakeover`: a holder is cut off from the data stores without a release. A taker may only
-- acquire after the whole lease plus the takeover margin, counted on its own clock, never before.
-- Value must have stopped moving on the holder by itself before that, within its lease less the
-- move margin. When the holder is reconnected, its save must be refused and what it believed must
-- not be in the key. With two takers, the first hands the record to the second on request.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local SessionFormat = require("../../../src/core/session/SessionFormat")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "crashTakeover"

local function checkCrashTakeover(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { "A", "B" }, findings)
    local bound = SessionFormat.LEASE_SECONDS + SessionFormat.TAKEOVER_MARGIN_SECONDS
    local moveBound = SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS
    findings.measure("boundSeconds", bound)

    local cut = pickEvents(events, SCENARIO, "A", "cut", nil)[1]
    if cut == nil then
        if complete then
            findings.fail("the holder was never cut off")
        end
        return
    end

    -- The lease of the holder, on its own clock: from its last save to the instant value stopped
    -- moving.
    local lastSaved: CoreRunTypes.Event? = nil
    for _, signal in pickEvents(events, SCENARIO, "A", "signal.saved", nil) do
        if signal.fields.value == "Saved" and signal.n < cut.n then
            lastSaved = signal
        end
    end
    local closed: CoreRunTypes.Event? = nil
    for _, change in pickEvents(events, SCENARIO, "A", "signal.canMoveValueChanged", nil) do
        if closed == nil and change.fields.value == "closed" and change.n > cut.n then
            closed = change
        end
    end
    if closed == nil then
        findings.fail("value never stopped moving on the cut-off holder")
    elseif lastSaved ~= nil then
        local held = closed.t - lastSaved.t
        findings.measure("holderMovesClosedAfterSeconds", held)
        if held > moveBound + CoreRunFormat.LOCAL_SLACK_SECONDS then
            findings.fail(
                `value stopped moving on the holder {held} s after its last save, over the {moveBound} s of its lease`
            )
        end
    end

    -- The takers. The first one took the record from the cut-off holder: never before the bound.
    -- A later one got it from the first, which was alive and released on request: no bound there.
    local takers = 0
    local first: CoreRunTypes.Event? = nil
    for _, loaded in pickEvents(events, SCENARIO, nil, "load", nil) do
        if loaded.role == "A" then
            continue
        end
        local seconds = numberOf(loaded.fields, "seconds") or 0
        if loaded.fields.ok ~= true then
            findings.fail(`the load of {loaded.role} was refused after {seconds} s: {textOf(loaded.fields, "reason")}`)
            continue
        end
        takers += 1
        findings.measure(`load{loaded.role}Seconds`, seconds)
        if first == nil or loaded.at < first.at then
            first = loaded
        end
        if closed ~= nil and loaded.at < closed.at - CoreRunFormat.CLOCK_TOLERANCE_MS then
            findings.fail(`{loaded.role} held the record before value had stopped moving on the cut-off holder`)
        end
    end
    if first ~= nil then
        local seconds = numberOf(first.fields, "seconds") or 0
        local late = bound + SessionFormat.LOAD_POLL_LAST_SECONDS + CoreRunFormat.HANDOVER_SLACK_SECONDS
        findings.measure("takeoverSeconds", seconds)
        if seconds < bound then
            findings.fail(`{first.role} took the record after {seconds} s, before the bound of {bound} s`)
        elseif seconds > late then
            findings.doubt(`the takeover came after {seconds} s, later than the {late} s expected`)
        end
    elseif complete then
        findings.fail("no server took the record of the cut-off holder")
    end
    for _, late in pickEvents(events, SCENARIO, nil, "late", nil) do
        findings.note(`{late.role} came after the takeover and did not play`)
    end
    if takers == 1 then
        findings.note("one taker only: the hand-over between two takers was not played")
    elseif takers == 2 then
        local handed = pickEvents(events, SCENARIO, nil, "handedOver", nil)[1]
        local released = if handed then pickEvents(events, SCENARIO, handed.role, "signal.released", nil)[1] else nil
        if released == nil or released.fields.value ~= "Requested" then
            findings.fail("the first taker did not hand the record over on the request of the second")
        end
    end

    -- The stale holder, once reconnected.
    local met = pickEvents(events, SCENARIO, "A", "met", nil)[1]
    local stale: CoreRunTypes.Event? = nil
    for _, saved in pickEvents(events, SCENARIO, "A", "save", nil) do
        if saved.n > cut.n then
            stale = saved
        end
    end
    if met ~= nil and met.fields.met ~= true then
        findings.doubt("the holder was reconnected before a taker said it was done")
    end
    if stale ~= nil and takers > 0 then
        if stale.fields.outcome ~= "NotOwned" then
            findings.fail(`the save of the former holder answered {textOf(stale.fields, "outcome")}, not NotOwned`)
        elseif #pickEvents(events, SCENARIO, "A", "signal.sessionLost", nil) == 0 then
            findings.fail("the former holder was never told its session was lost")
        end
    end

    -- What the key holds at the end: what the holder saved and one coin per taker, nothing stale.
    local coins = CoreRunFormat.CRASH_COINS + takers * CoreRunFormat.TAKER_COINS
    local final = pickEvents(events, SCENARIO, nil, "finalSave", nil)[1]
    if final ~= nil then
        if final.fields.outcome ~= "Saved" then
            findings.fail(`the last save of the final holder answered {textOf(final.fields, "outcome")}`)
        elseif numberOf(final.fields, "coins") ~= coins then
            findings.fail(`the final holder has {textOf(final.fields, "coins")} coins, expected {coins}`)
        end
    elseif complete and takers > 0 then
        findings.doubt("the final holder never made its last save")
    end
    for _, snapshot in pickEvents(events, SCENARIO, nil, "snapshot", nil) do
        local label = textOf(snapshot.fields, "label")
        if (label == "afterStale" or label == "end") and snapshot.fields.readable == true and takers > 0 then
            local held = numberOf(snapshot.fields, "coins") or 0
            if held >= CoreRunFormat.STALE_COINS then
                findings.fail(`the stale data of the former holder is in the key at "{label}": {held} coins`)
            elseif held ~= coins then
                findings.fail(`the key holds {held} coins at "{label}", expected {coins}`)
            end
        end
    end
end

return checkCrashTakeover
