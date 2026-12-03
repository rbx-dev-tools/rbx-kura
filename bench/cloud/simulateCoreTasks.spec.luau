-- Runs what the tasks of the core suite run, on simulated servers, and judges it the way the
-- runner judges a real run: every scenario must pass there before they are taken to Roblox.
local CoreRunFormat = require("../realcore/CoreRunFormat")
local CoreRunTypes = require("../realcore/CoreRunTypes")
local SpecTypes = require("../spec/SpecTypes")
local judgeRun = require("../realcore/judgeRun")
local parseEvents = require("../realcore/parseEvents")
local serde = require("@lune/serde")
local simulateCoreTasks = require("./simulateCoreTasks")

local function encode(value: unknown): string
    return serde.encode("json", value)
end

local function decode(json: string): unknown
    return serde.decode("json", json)
end

local function run(seed: number, roles: { string }, late: { [string]: number }?): ({ CoreRunTypes.Event }, number)
    local lines: { string } = {}
    for _, printed in simulateCoreTasks(seed, "local-0a1b2c3d", roles, encode, late) do
        table.move(printed, 1, #printed, #lines + 1, lines)
    end
    return parseEvents(lines, decode)
end

return function(spec: SpecTypes.Spec)
    spec.test("every scenario passes on simulated servers, whatever the seed", function(expect)
        for seed = 1, 4 do
            local events, unreadable = run(seed, CoreRunFormat.TASK_ROLES)
            local judgement = judgeRun(events)
            expect.equal(unreadable, 0, `seed {seed}`)
            expect.equal(judgement.defects, {}, `seed {seed}: the library reported no defect`)
            table.sort(judgement.done)
            expect.equal(judgement.done, { "A", "B", "C", "D", "E", "F" }, `seed {seed}: every role reached its end`)
            expect.equal(#judgement.reports, #CoreRunFormat.SCENARIOS)
            for _, report in judgement.reports do
                local why = table.concat(report.failures, "; ") .. table.concat(report.doubts, "; ")
                expect.equal(report.verdict, "pass", `seed {seed}, {report.scenario}: {why}`)
            end
        end
    end)

    spec.test("the core that reads the budget and keeps a large reserve stretches every renewal", function(expect)
        local judgement = judgeRun((run(1, CoreRunFormat.TASK_ROLES)))
        local held = judgement.reports[table.find(CoreRunFormat.SCENARIOS, "budgetHold") or 0]
        expect.equal(held.scenario, "budgetHold")
        expect.equal(held.verdict, "pass", table.concat(held.failures, "; "))
        expect.truthy(held.measures.savesThatWaited > 0, "the saves waited for the budget")
        expect.truthy(held.measures.longestSecondsBetweenSaves > 15, "stretched past the period")
        expect.truthy(held.measures.longestSecondsBetweenSaves <= 23, "and never past what the lease allows")
        expect.truthy(held.measures.savesPerRecordPerMinute < 3.6, "about three saves a minute for a record")
        expect.truthy(held.measures.lowestUpdateAsyncBudget >= 1, "the budget of the server never ran empty")

        -- Without the role, the measurement is in doubt and the other scenarios are judged alike.
        local without = judgeRun((run(1, CoreRunFormat.ROLES)))
        expect.equal(without.reports[table.find(CoreRunFormat.SCENARIOS, "budgetHold") or 0].verdict, "inconclusive")
    end)

    spec.test("the takers wait the whole lease and its margin, and the first hands over to the second", function(expect)
        local judgement = judgeRun((run(1, CoreRunFormat.ROLES)))
        local crash = judgement.reports[table.find(CoreRunFormat.SCENARIOS, "crashTakeover") or 0]
        expect.equal(crash.scenario, "crashTakeover")
        expect.truthy(crash.measures.takeoverSeconds >= 35, "never before the bound")
        expect.truthy(crash.measures.takeoverSeconds < 49, "and not long after it")
        expect.equal(crash.measures.playerEpochs, 3, "the holder, then each taker")
        expect.truthy(crash.measures.holderMovesClosedAfterSeconds <= 26, "value stopped moving on the holder in time")
        expect.truthy(crash.measures.playerOwnerGapMs > 0, "no two servers could move value at once")
    end)

    spec.test("a simulated server lives on after its task: the record it left held is still renewed", function(expect)
        local judgement = judgeRun((run(2, CoreRunFormat.ROLES)))
        expect.truthy(string.find(judgement.taskEnd, "lived on", 1, true), judgement.taskEnd)
    end)

    spec.test("with one taker the takeover is still judged, and says the hand-over was not played", function(expect)
        local judgement = judgeRun((run(1, { "A", "B" })))
        local crash = judgement.reports[table.find(CoreRunFormat.SCENARIOS, "crashTakeover") or 0]
        expect.equal(crash.verdict, "pass", table.concat(crash.failures, "; ") .. table.concat(crash.doubts, "; "))
        expect.equal(#crash.notes, 1)
        expect.equal(crash.measures.playerEpochs, 2)
    end)

    spec.test("a task that stayed queued does not fail the run", function(expect)
        -- Late by more than the first takeover: the third task finds the record taken and stays out.
        -- Late by less: it is served by the first taker, in less than a lease. Late for the other two:
        -- they wait for each other before they start.
        local cases: { [string]: { [string]: number } } =
            { out = { C = 150 }, served = { C = 25 }, apart = { B = 60 }, behind = { A = 45 } }
        for name, late in cases do
            for seed = 1, 3 do
                local judgement = judgeRun((run(seed, CoreRunFormat.TASK_ROLES, late)))
                expect.equal(judgement.defects, {}, name)
                for _, report in judgement.reports do
                    local why = table.concat(report.failures, "; ") .. table.concat(report.doubts, "; ")
                    expect.equal(report.verdict, "pass", `{name}, seed {seed}, {report.scenario}: {why}`)
                end
            end
        end
    end)

    spec.test("a role that never ran leaves its scenarios undecided, not failed", function(expect)
        local judgement = judgeRun((run(1, { "A" })))
        local verdicts: { [string]: string } = {}
        for _, report in judgement.reports do
            verdicts[report.scenario] = report.verdict
        end
        expect.equal(verdicts.handoff, "inconclusive")
        expect.equal(verdicts.releaseRequest, "inconclusive")
        expect.equal(verdicts.leaseUnconfirmed, "pass", "the one scenario a single server plays")
        expect.equal(verdicts.crashTakeover, "inconclusive")
    end)
end
