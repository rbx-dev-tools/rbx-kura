-- Proves that the judge bites: the events of a good run on simulated servers, changed in one
-- place the way a broken protocol would have sent them, must fail the scenario they belong to, or
-- leave it undecided when the evidence is only a matter of clocks.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local SpecTypes = require("../spec/SpecTypes")
local judgeRun = require("./judgeRun")
local parseEvents = require("./parseEvents")
local serde = require("@lune/serde")
local simulateCoreTasks = require("../cloud/simulateCoreTasks")

type Event = CoreRunTypes.Event

local function encode(value: unknown): string
    return serde.encode("json", value)
end

local lines: { string } = {}
local printedByRole = simulateCoreTasks(1, "local-0a1b2c3d", CoreRunFormat.TASK_ROLES, encode)
for _, printed in printedByRole do
    table.move(printed, 1, #printed, #lines + 1, lines)
end

-- Which of B and C took the record of the cut-off holder, and which was then served by it: the
-- seed decides.
local FIRST, SECOND = "B", "C"
for _, line in lines do
    if string.find(line, '"name":"first"', 1, true) ~= nil and string.find(line, '"role":"C"', 1, true) ~= nil then
        FIRST, SECOND = "C", "B"
    end
end

-- A fresh copy of the events of the good run.
local function goodEvents(): { Event }
    local events = parseEvents(lines, function(json: string): unknown
        return serde.decode("json", json)
    end)
    return events
end

-- A fresh copy of the events of the good run, changed by `change`, and what the judge says.
local function judged(change: (event: Event) -> ()): { [string]: CoreRunTypes.ScenarioReport }
    local events = goodEvents()
    for _, event in events do
        change(event)
    end
    local reports: { [string]: CoreRunTypes.ScenarioReport } = {}
    for _, report in judgeRun(events).reports do
        reports[report.scenario] = report
    end
    return reports
end

local function is(event: Event, scenario: string, role: string, name: string): boolean
    return event.scenario == scenario and event.role == role and event.name == name
end

return function(spec: SpecTypes.Spec)
    spec.test("the good run passes, so every failure below comes from the change", function(expect)
        for scenario, report in judged(function() end) do
            expect.equal(report.verdict, "pass", scenario)
        end
    end)

    spec.test("a takeover before the lease and its margin fails", function(expect)
        local reports = judged(function(event)
            if is(event, "crashTakeover", FIRST, "load") then
                event.fields.seconds = 34.2
            end
        end)
        expect.equal(reports.crashTakeover.verdict, "fail")
        expect.truthy(string.find(reports.crashTakeover.failures[1], "before the bound of 35 s", 1, true) ~= nil)
        expect.equal(reports.handoff.verdict, "pass", "the other scenarios are not touched")
    end)

    spec.test("the bound is for the takeover: a second taker served on request may be quicker", function(expect)
        local reports = judged(function(event)
            if is(event, "crashTakeover", SECOND, "load") then
                event.fields.seconds = 12
            end
        end)
        expect.equal(reports.crashTakeover.verdict, "pass", table.concat(reports.crashTakeover.failures, "; "))
        local late = judged(function(event)
            if is(event, "crashTakeover", SECOND, "met") then
                event.name = "late"
            elseif event.scenario == "crashTakeover" and event.role == SECOND and event.name ~= "begin" then
                event.name = if event.name == "end" then "end" else "dropped"
            end
        end)
        expect.truthy(#late.crashTakeover.notes >= 1, "a taker that came too late is said so")
    end)

    spec.test("two servers able to move value at once fail, and a close call is undecided", function(expect)
        -- When value became free to move on the taker B in the good run.
        local opened = 0
        for _, event in goodEvents() do
            if is(event, "releaseRequest", "B", "signal.canMoveValueChanged") and event.fields.value == "open" then
                opened = event.at
            end
        end
        -- Only the holder A changes: value stops moving on it `overlapMs` after value could move on
        -- the taker. The taker is left as it ran: it keeps the record past the tolerance of two
        -- clocks (`TAKER_HOLD_SECONDS`), so a holder that stopped late shows as a second owner.
        local function closedLate(overlapMs: number)
            return judged(function(event)
                if
                    is(event, "releaseRequest", "A", "signal.canMoveValueChanged")
                    and event.fields.value == "closed"
                then
                    event.at = opened + overlapMs
                end
            end)
        end
        expect.truthy(opened > 0, "value became free to move on the taker in the good run")
        local far = closedLate(60000).releaseRequest
        expect.equal(far.verdict, "fail")
        expect.truthy(string.find(far.failures[1], "two owners", 1, true), far.failures[1])
        -- Half a second is an overlap inside the tolerance of two wall clocks.
        local near = closedLate(500).releaseRequest
        expect.equal(near.verdict, "inconclusive", table.concat(near.failures, "; "))
    end)

    spec.test("value that never stops moving on the cut-off holder fails", function(expect)
        local reports = judged(function(event)
            if is(event, "crashTakeover", "A", "signal.canMoveValueChanged") and event.fields.value == "closed" then
                event.name = "dropped"
            end
        end)
        expect.equal(reports.crashTakeover.verdict, "fail")
    end)

    spec.test("a stale save that is accepted, or stale data in the key, fails", function(expect)
        local accepted = judged(function(event)
            if is(event, "crashTakeover", "A", "save") and event.fields.outcome == "NotOwned" then
                event.fields.outcome = "Saved"
            end
        end)
        expect.equal(accepted.crashTakeover.verdict, "fail")
        local written = judged(function(event)
            if is(event, "crashTakeover", "A", "snapshot") and event.fields.label == "afterStale" then
                event.fields.coins = 1020
            end
        end)
        expect.equal(written.crashTakeover.verdict, "fail")
        expect.truthy(string.find(written.crashTakeover.failures[1], "stale data", 1, true) ~= nil)
    end)

    spec.test("an epoch that goes down, two owners in one epoch and a write by a non-owner fail", function(expect)
        local down = judged(function(event)
            if is(event, "crashTakeover", SECOND, "snapshot") and event.fields.label == "end" then
                event.fields.epoch = 1
            end
        end)
        expect.equal(down.crashTakeover.verdict, "fail")
        -- The second taker reads the epoch of the first in every snapshot it takes.
        local firstEpoch = 0
        for _, event in goodEvents() do
            if is(event, "crashTakeover", FIRST, "snapshot") and event.fields.label == "taken" then
                local epoch = event.fields.epoch
                firstEpoch = if type(epoch) == "number" then epoch else 0
            end
        end
        expect.truthy(firstEpoch > 0, "the first taker saw its epoch in the good run")
        local shared = judged(function(event)
            if is(event, "crashTakeover", SECOND, "snapshot") then
                event.fields.epoch = firstEpoch
            end
        end)
        expect.equal(shared.crashTakeover.verdict, "fail")
        expect.truthy(
            string.find(table.concat(shared.crashTakeover.failures, "; "), "two owners in epoch", 1, true) ~= nil,
            table.concat(shared.crashTakeover.failures, "; ")
        )
        local foreign = judged(function(event)
            if is(event, "erroredSave", "A", "snapshot") and event.fields.label == "resolved" then
                event.fields.lastSession = "0badc0de#9"
            end
        end)
        expect.equal(foreign.erroredSave.verdict, "fail")
        expect.truthy(string.find(foreign.erroredSave.failures[1], "non-owner", 1, true) ~= nil)
    end)

    spec.test("an update the holder made and the taker does not see fails", function(expect)
        local reports = judged(function(event)
            if is(event, "releaseRequest", "B", "load") then
                event.fields.coins = 11
            end
        end)
        expect.equal(reports.releaseRequest.verdict, "fail")
    end)

    spec.test("a release that was not asked for, and a hand-over past its bound, fail", function(expect)
        local unasked = judged(function(event)
            if is(event, "releaseRequest", "A", "signal.released") then
                event.fields.value = "Saved"
            end
        end)
        expect.equal(unasked.releaseRequest.verdict, "fail")
        local slow = judged(function(event)
            if is(event, "releaseRequest", "B", "load") then
                event.fields.seconds = 31
            end
        end)
        expect.equal(slow.releaseRequest.verdict, "fail")
    end)

    spec.test("a landed save that is not recognised fails; one that did not raise is undecided", function(expect)
        local unresolved = judged(function(event)
            if is(event, "erroredSave", "A", "signal.saveResolved") then
                event.fields.value = "Failed"
            end
        end)
        expect.equal(unresolved.erroredSave.verdict, "fail")
        local quiet = judged(function(event)
            if is(event, "erroredSave", "A", "save") and event.fields.outcome == "Unknown" then
                event.fields.outcome = "Saved"
            end
        end)
        expect.equal(quiet.erroredSave.verdict, "inconclusive")
    end)

    spec.test("value found free to move before the lease is confirmed fails", function(expect)
        local looked = judged(function(event)
            if is(event, "leaseUnconfirmed", "A", "confirmed") then
                event.fields.looksOpen = 1
            end
        end)
        expect.equal(looked.leaseUnconfirmed.verdict, "fail")
        local adopted = judged(function(event)
            if is(event, "leaseUnconfirmed", "A", "adopted") then
                event.fields.canMoveValue = true
            end
        end)
        expect.equal(adopted.leaseUnconfirmed.verdict, "fail")
    end)

    spec.test("a renewal that does not land, a record not held and an empty budget fail the renewals", function(expect)
        local good = judged(function() end).renewals
        expect.equal(good.measures.recordsHeld, 15, "five records on each of the three servers")
        expect.truthy(good.measures.renewalsPerRecordPerMinuteC > 5, "about six renewals a minute and a record")

        local changed = false
        local throttled = judged(function(event)
            local renewal = is(event, "renewals", "C", "signal.saved") and event.fields.value == "Saved"
            if renewal and event.fields.revision == 3 and not changed then
                changed = true
                event.fields.value = "Failed"
            end
        end)
        expect.truthy(changed, "a renewal of C was found")
        expect.equal(throttled.renewals.verdict, "fail")
        expect.truthy(string.find(throttled.renewals.failures[1], "a renewal of C answered Failed", 1, true) ~= nil)
        expect.equal(throttled.crashTakeover.verdict, "pass", "the other scenarios are not touched")

        local short = judged(function(event)
            if is(event, "renewals", "A", "budget") and event.fields.label == "start" then
                event.fields.held = 4
            end
        end)
        expect.equal(short.renewals.verdict, "fail")

        local empty = judged(function(event)
            if is(event, "renewals", "B", "budget") and event.fields.label == "sample" then
                event.fields.UpdateAsync = 0
            end
        end)
        expect.equal(empty.renewals.verdict, "fail")
    end)

    spec.test("a record that stops saving, or never saves, fails the budget hold", function(expect)
        expect.equal(judged(function() end).budgetHold.verdict, "pass", "the good run")
        -- The saves of one record of D are taken out of the scenario: after its first, or all.
        local function silenced(keepFirst: boolean): CoreRunTypes.ScenarioReport
            local record: unknown, kept = nil, false
            return judged(function(event)
                if is(event, "budgetHold", "D", "signal.saved") then
                    record = if record == nil then event.fields.id else record
                    if event.fields.id == record then
                        if keepFirst and not kept then
                            kept = true
                        else
                            event.scenario = "elsewhere"
                        end
                    end
                end
            end).budgetHold
        end
        expect.equal(silenced(true).verdict, "fail", "a record that stops saving")
        expect.equal(silenced(false).verdict, "fail", "a record never saved")
    end)

    spec.test("a part that threw fails its scenario, and a part cut short leaves it undecided", function(expect)
        local threw = judged(function(event)
            if is(event, "handoff", "B", "end") then
                event.fields.ok = false
                event.fields.problem = "attempt to index nil"
            end
        end)
        expect.equal(threw.handoff.verdict, "fail")
        local cut = judged(function(event)
            if event.scenario == "erroredSave" and event.role == "B" then
                event.scenario = "elsewhere"
            end
        end)
        expect.equal(cut.erroredSave.verdict, "inconclusive")
    end)

    spec.test(
        "a restore that takes a held or an erased record, or an erasure that leaves the key, fails",
        function(expect)
            local function changed(name: string, fields: { [string]: unknown }): string
                return judged(function(event)
                    if is(event, "support", "E", name) then
                        for field, value in fields do
                            event.fields[field] = value
                        end
                    end
                end).support.verdict
            end
            expect.equal(changed("restoreHeld", { ok = true, reason = "nil" }), "fail", "a held record restored")
            local function second(name: string): string
                return judged(function(event)
                    if is(event, "support", "F", name) then
                        event.fields.ok = true
                    end
                end).support.verdict
            end
            expect.equal(second("takerRestore"), "fail", "a record held elsewhere restored")
            expect.equal(second("takerErase"), "fail", "a record held elsewhere erased")
            expect.equal(changed("restoreErased", { ok = true, reason = "nil" }), "fail", "an erased key restored")
            expect.equal(changed("listed", { count = 0 }), "fail", "no version listed")
            expect.equal(
                judged(function(event)
                    if is(event, "support", "E", "snapshot") and event.fields.label == "erased" then
                        event.fields.present = true
                    end
                end).support.verdict,
                "fail",
                "the key kept after the erasure"
            )
            expect.equal(
                judged(function(event)
                    if is(event, "support", "E", "snapshot") and event.fields.label == "restored" then
                        event.fields.coins = 0
                    end
                end).support.verdict,
                "fail",
                "the restore brought back other coins"
            )
        end
    )
end
