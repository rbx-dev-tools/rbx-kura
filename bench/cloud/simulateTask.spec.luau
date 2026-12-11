-- Runs what the Roblox server runs, on the simulated engine: the real harness, the recording store,
-- every measurement and the records they send, read back the way the runner reads them.
local SpecTypes = require("../spec/SpecTypes")
local conformanceCases = require("../conformance/conformanceCases")
local parseOutputLines = require("./parseOutputLines")
local simulateTask = require("./simulateTask")

return function(spec: SpecTypes.Spec)
    local lines, outside = simulateTask({ runId = "local-0a1b2c3d", hourWindowSeconds = 75 }, true)
    local output = parseOutputLines(lines)

    spec.test("every case sends one record, and the task reaches its end", function(expect)
        expect.equal(#output.cases, #conformanceCases)
        expect.equal(output.unreadable, 0)
        expect.truthy(output.done, "the end record")
        for index, case in conformanceCases do
            expect.equal(output.cases[index].name, case.name)
        end
    end)

    spec.test("a case runs unless it needs a fake or outlasts a task, and passes on the fake", function(expect)
        local passed = 0
        for index, case in conformanceCases do
            local record = output.cases[index]
            if #case.needs > 0 or case.slow then
                expect.equal(record.status, "skipped", case.name)
                expect.truthy(record.message, "a skipped case says why")
            else
                expect.equal(record.status, "pass", `{case.name}: {record.message or ""}`)
                passed += 1
            end
        end
        expect.equal(passed, 15, "the cases that run on the real service")
    end)

    spec.test("the errors the store raised during a case come back with it", function(expect)
        local seen = 0
        for _, record in output.cases do
            for _, raised in record.errors do
                expect.truthy(raised.op == "SetAsync" or raised.op == "UpdateAsync", raised.op)
                expect.truthy(#raised.message > 0, "the text")
                seen += 1
            end
        end
        expect.truthy(seen > 0, "the values a store refuses raise errors")
    end)

    spec.test("every measurement sends a record, and none fails", function(expect)
        local byName = {}
        for _, measure in output.measures do
            byName[measure.name] = measure
            expect.truthy(measure.status ~= "failed", `{measure.name}: {measure.reading}`)
            expect.truthy(#measure.reading > 0 and #measure.fake > 0, "a reading and what the fake does")
        end
        expect.equal(#output.measures, 14)
        expect.equal(byName.budgetFamilies.status, "measured")
        expect.truthy(
            string.find(byName.budgetFamilies.reading, "unreadable: StandardRead, StandardWrite", 1, true) ~= nil,
            "the fake has the legacy family only"
        )
        expect.equal(byName.experienceBudget.status, "skipped")
        expect.equal(byName.messagingAfterFreeze.status, "skipped")
        expect.equal(byName.updateReadsCache.status, "measured", "the outside writer was seen")
        expect.equal(byName.keyThroughput.status, "measured")
        expect.truthy(
            string.find(byName.keyInfoInTransform.reading, "belonged to the value", 1, true) ~= nil
                and string.find(byName.keyInfoInTransform.reading, "CreatedTime kept", 1, true) ~= nil,
            byName.keyInfoInTransform.reading
        )
        expect.equal(byName.closedThreadResumed.status, "measured")
        expect.equal(byName.savePathLargeRecord.status, "measured")
        expect.truthy(
            string.find(byName.savePathLargeRecord.reading, "on a record of 10", 1, true) ~= nil,
            "a record of about a megabyte"
        )
        expect.truthy(outside.sent > 0 and outside.failed == 0, "the outside writes")
    end)

    spec.test("with no writer outside, the measurements that need one are skipped", function(expect)
        local alone = parseOutputLines((simulateTask({ runId = "local-0a1b2c3d", hourWindowSeconds = 75 }, false)))
        for _, measure in alone.measures do
            local needsOutside = measure.name == "updateReadsCache"
                or measure.name == "rerunCost"
                or measure.name == "staleCacheCommit"
            if needsOutside then
                expect.equal(measure.status, "skipped", measure.name)
            end
        end
        expect.truthy(alone.done)
    end)
end
