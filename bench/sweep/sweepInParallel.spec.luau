-- Starts real worker processes: Lune must be on the path, or named by the `LUNE` environment
-- variable (`bench/sweep/luneProgram`).
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SpecTypes = require("../spec/SpecTypes")
local SweepTypes = require("./SweepTypes")
local adapterFactories = require("../adapters/adapterFactories")
local formatSweep = require("./formatSweep")
local luneProgram = require("./luneProgram")
local runSweep = require("./runSweep")
local scenarios = require("../scenarios/scenarios")
local sweepInParallel = require("./sweepInParallel")

local function named(names: { string }): { ScenarioTypes.Scenario }
    local chosen: { ScenarioTypes.Scenario } = {}
    for _, scenario in scenarios do
        if table.find(names, scenario.name) then
            table.insert(chosen, scenario)
        end
    end
    return chosen
end

local function sweep(
    adapter: string,
    names: { string },
    seeds: number,
    jobs: number,
    limits: ScenarioTypes.RunLimits?
): ({ SweepTypes.ScenarioSummary }, { SweepTypes.RunFailure })
    return runSweep({
        adapterName = adapter,
        adapter = adapterFactories[adapter](),
        scenarios = named(names),
        seeds = seeds,
        cacheOff = false,
        limits = limits or { seconds = 120, heapMB = 1024 },
        jobs = jobs,
        lune = luneProgram(nil),
        killAfter = 150,
        say = function() end,
    })
end

local function brokenPlan(how: string, killAfter: number): sweepInParallel.Plan
    return {
        program = luneProgram(nil),
        arguments = { "run", "bench/sweep/brokenWorker", "--", how },
        jobs = 2,
        killAfter = killAfter,
        ended = function() end,
    }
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

    spec.test("a run past its limits fails the same way in one process and in a worker", function(expect)
        local limits = { seconds = 120, heapMB = 1 }
        for _, jobs in { 1, 2 } do
            local summaries, failed = sweep("profilestore", { "soup" }, 2, jobs, limits)
            expect.equal(#failed, 2, `{jobs} jobs: both seeds failed`)
            expect.equal(summaries[1].seeds, 0, `{jobs} jobs: no seed is in the summary`)
            for index, failure in failed do
                expect.equal(failure.seed, index, `{jobs} jobs: the failures are in the order of the seeds`)
                expect.truthy(string.find(failure.message, "abandoned at", 1, true), failure.message)
            end
        end
    end)

    spec.test("a worker that dies is the failure of its seed, and the next seed still runs", function(expect)
        local units: { sweepInParallel.Unit } = {}
        for seed = 1, 3 do
            table.insert(units, { scenario = "soup", seed = seed })
        end
        local outcomes, failed = sweepInParallel(units, brokenPlan("dies", 60))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(#failed, 3, "every seed failed")
        for _, failure in failed do
            expect.truthy(string.find(failure.message, "code 5", 1, true), failure.message)
            expect.truthy(string.find(failure.message, "broken on purpose", 1, true), failure.message)
        end
    end)

    spec.test("a worker that never answers is killed and its seed failed", function(expect)
        local started = os.clock()
        local outcomes, failed = sweepInParallel({ { scenario = "soup", seed = 1 } }, brokenPlan("silent", 1))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(#failed, 1, "the seed failed")
        expect.truthy(string.find(failed[1].message, "killed by the sweep", 1, true), failed[1].message)
        expect.truthy(os.clock() - started < 10, "killed within seconds")
    end)

    spec.test("an answer that cannot be read is the failure of its seed", function(expect)
        local outcomes, failed = sweepInParallel({ { scenario = "soup", seed = 1 } }, brokenPlan("garbled", 60))
        expect.equal(#outcomes, 0, "no outcome")
        expect.equal(#failed, 1, "the seed failed")
        expect.truthy(string.find(failed[1].message, "unreadable answer", 1, true), failed[1].message)
    end)
end
