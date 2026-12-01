-- Starts real worker processes: Lune is found as `bench/sweep/luneProgram` says (`LUNE`, else the
-- binary of rokit, else `lune` on the path).
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SpecTypes = require("../spec/SpecTypes")
local SweepTypes = require("./SweepTypes")
local adapterFactories = require("../adapters/adapterFactories")
local formatSweep = require("./formatSweep")
local luneProgram = require("./luneProgram")
local runSweep = require("./runSweep")
local scenarioNamed = require("../scenarios/scenarioNamed")
local sweepInParallel = require("./sweepInParallel")

local function sweep(
    adapter: string,
    names: { string },
    seeds: number,
    jobs: number,
    limits: ScenarioTypes.RunLimits?
): ({ SweepTypes.ScenarioSummary }, { SweepTypes.RunFailure })
    local chosen: { ScenarioTypes.Scenario } = {}
    for _, name in names do
        local scenario = scenarioNamed(name)
        if scenario == nil then
            error(`no scenario named {name}`)
        end
        table.insert(chosen, scenario)
    end
    return runSweep({
        adapterName = adapter,
        adapter = adapterFactories[adapter](),
        scenarios = chosen,
        seeds = seeds,
        cacheOff = false,
        limits = limits or { seconds = 120, heapMB = 1024 },
        jobs = jobs,
        lune = luneProgram(nil),
        killAfter = 150,
        say = function() end,
    })
end

local function brokenPlan(how: string, killAfter: number, jobs: number?): SweepTypes.Plan
    return {
        program = luneProgram(nil),
        arguments = { "run", "bench/sweep/brokenWorker", "--", how, luneProgram(nil) },
        jobs = jobs or 2,
        killAfter = killAfter,
        ended = function() end,
    }
end

local function soup(count: number): { SweepTypes.Unit }
    local units: { SweepTypes.Unit } = {}
    for seed = 1, count do
        table.insert(units, { scenario = "soup", seed = seed })
    end
    return units
end

-- The kinds of the failures, in order.
local function kinds(failures: { SweepTypes.RunFailure }): { string }
    local list: { string } = {}
    for _, failure in failures do
        table.insert(list, failure.kind)
    end
    return list
end

return function(spec: SpecTypes.Spec)
    spec.test("workers write the report one process writes, byte for byte", function(expect)
        local cases: { { adapter: string, names: { string } } } = {
            {
                adapter = "profilestore",
                names = { "frozenServer", "receiptReplay", "giftThenCrash", "transactionInterleaved" },
            },
            { adapter = "naive-modules", names = { "transactionInterleaved", "floodedInbox", "refusedString" } },
        }
        for _, case in cases do
            local alone, aloneFailed = sweep(case.adapter, case.names, 3, 1)
            local split, splitFailed = sweep(case.adapter, case.names, 3, 3)
            expect.equal(#aloneFailed, 0, `{case.adapter}: no run failed in one process`)
            expect.equal(#splitFailed, 0, `{case.adapter}: no run failed in the workers`)
            expect.truthy(formatSweep(alone) == formatSweep(split), `{case.adapter}: the two reports differ`)
        end
    end)

    spec.test("a run past its heap fails the same way in one process and in a worker", function(expect)
        local limits = { seconds = 120, heapMB = 1 }
        for _, jobs in { 1, 2 } do
            local summaries, failed = sweep("profilestore", { "soup" }, 2, jobs, limits)
            expect.equal(kinds(failed), { "heapLimit", "heapLimit" }, `{jobs} jobs`)
            expect.equal(summaries[1].seeds, 0, `{jobs} jobs: no seed is in the summary`)
            for index, failure in failed do
                expect.equal(failure.seed, index, `{jobs} jobs: the failures are in the order of the seeds`)
            end
        end
    end)

    spec.test("a worker that dies is the failure of its seed, and the next seed still runs", function(expect)
        local outcomes, failed = sweepInParallel(soup(3), brokenPlan("dies", 60))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(kinds(failed), { "died", "died", "died" }, "every seed failed")
        for _, failure in failed do
            if failure.kind == "died" then
                expect.equal(failure.code, 5, "its exit code")
                -- Read to the end before the failure is recorded, never cut short.
                expect.truthy(string.find(failure.errors, "broken on purpose", 1, true), failure.errors)
            end
        end
    end)

    spec.test("a worker that never answers is killed and its seed failed", function(expect)
        local started = os.clock()
        local outcomes, failed = sweepInParallel(soup(1), brokenPlan("silent", 1))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(kinds(failed), { "killed" }, "the seed failed")
        expect.truthy(os.clock() - started < 10, "killed within seconds")
    end)

    spec.test("a kill that does not close the output still frees the slot at once", function(expect)
        -- The shim is killed, the Lune it started keeps the output open for 20 seconds: the sweep
        -- must not wait for it, and the next seed goes to a fresh worker.
        local started = os.clock()
        local outcomes, failed = sweepInParallel(soup(2), brokenPlan("shim", 1, 1))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(kinds(failed), { "killed", "killed" }, "both seeds failed")
        expect.truthy(os.clock() - started < 10, `both killed within seconds, not {os.clock() - started}`)
    end)

    spec.test("an answer that cannot be read is the failure of its seed", function(expect)
        local outcomes, failed = sweepInParallel(soup(1), brokenPlan("garbled", 60))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(kinds(failed), { "unreadable" })
    end)

    spec.test("an answer for another seed is the failure of the seed asked", function(expect)
        local outcomes, failed = sweepInParallel(soup(1), brokenPlan("stranger", 60))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(kinds(failed), { "wrongRun" })
        local failure = failed[1]
        if failure.kind == "wrongRun" then
            expect.equal({ failure.seed, failure.answeredSeed }, { 1, 2 }, "the seed asked and the seed answered")
        end
    end)

    spec.test("a worker that cannot start fails every seed, and the sweep ends", function(expect)
        local plan = brokenPlan("answers", 60)
        plan.program = "no-such-program-of-the-bench"
        local outcomes, failed = sweepInParallel(soup(3), plan)
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(kinds(failed), { "cannotStart", "cannotStart", "cannotStart" })
    end)

    spec.test("an error of the progress callback counts no seed twice", function(expect)
        local plan = brokenPlan("answers", 60)
        local told: { [number]: number } = {}
        plan.ended = function(unit: SweepTypes.Unit)
            told[unit.seed] = (told[unit.seed] or 0) + 1
            if unit.seed == 2 then
                error("the progress line broke")
            end
        end
        local message = expect.fails(function()
            sweepInParallel(soup(6), plan)
        end, "the sweep raises the error once its workers are done")
        expect.truthy(string.find(message, "the progress line broke", 1, true), message)
        expect.equal(told, { 1, 1, 1, 1, 1, 1 }, "each seed told once")
    end)

    spec.test("workers that answer give every outcome once", function(expect)
        local outcomes, failed = sweepInParallel(soup(6), brokenPlan("answers", 60))
        expect.equal(#failed, 0, "no failure")
        local seeds: { number } = {}
        for _, outcome in outcomes do
            table.insert(seeds, outcome.seed)
        end
        table.sort(seeds)
        expect.equal(seeds, { 1, 2, 3, 4, 5, 6 })
    end)
end
