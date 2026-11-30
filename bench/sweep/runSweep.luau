-- A sweep: the seeds 1 to `seeds` of every scenario asked, against one adapter, in this process
-- (`jobs` 1) or split over worker processes. Both give the same summaries, byte for byte once
-- formatted: the workers run the same `runSeed`, and `summariseSeeds` folds the outcomes in the
-- order of the seeds whoever ran them. Progress goes to `say`, one line per scenario done.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepTypes = require("./SweepTypes")
local missingCapability = require("../scenarios/missingCapability")
local summariseSeeds = require("./summariseSeeds")
local sweepInParallel = require("./sweepInParallel")
local sweepScenario = require("./sweepScenario")

export type Request = {
    adapterName: string,
    adapter: AdapterTypes.Adapter,
    scenarios: { ScenarioTypes.Scenario },
    seeds: number,
    cacheOff: boolean,
    limits: ScenarioTypes.RunLimits,
    jobs: number,
    -- The program that runs a worker: Lune.
    lune: string,
    -- Real seconds after which the sweep kills a worker that is still in the same run.
    killAfter: number,
    say: (line: string) -> (),
}

local function runSweep(request: Request): ({ SweepTypes.ScenarioSummary }, { SweepTypes.RunFailure })
    local summaries: { SweepTypes.ScenarioSummary } = {}
    local failures: { SweepTypes.RunFailure } = {}
    local options: ScenarioTypes.RunOptions = { cacheOff = request.cacheOff, limits = request.limits }

    if request.jobs <= 1 then
        for _, scenario in request.scenarios do
            local started = os.clock()
            local summary, failed = sweepScenario(scenario, request.adapter, 1, request.seeds, options)
            table.insert(summaries, summary)
            table.move(failed, 1, #failed, #failures + 1, failures)
            request.say(`{scenario.name}: {summary.seeds} seeds in {string.format("%.1f", os.clock() - started)} s`)
        end
        return summaries, failures
    end

    local units: { sweepInParallel.Unit } = {}
    local left: { [string]: number } = {}
    local hostSeconds: { [string]: number } = {}
    for _, scenario in request.scenarios do
        if missingCapability(scenario, request.adapter) == nil then
            left[scenario.name] = request.seeds
            hostSeconds[scenario.name] = 0
            for seed = 1, request.seeds do
                table.insert(units, { scenario = scenario.name, seed = seed })
            end
        end
    end
    local arguments = { "run", "bench", "--", "worker", "--adapter", request.adapterName }
    table.move({ "--run-seconds", tostring(request.limits.seconds) }, 1, 2, #arguments + 1, arguments)
    table.move({ "--run-mb", tostring(request.limits.heapMB) }, 1, 2, #arguments + 1, arguments)
    if request.cacheOff then
        table.move({ "--cache", "off" }, 1, 2, #arguments + 1, arguments)
    end
    local outcomes, failed = sweepInParallel(units, {
        program = request.lune,
        arguments = arguments,
        jobs = request.jobs,
        killAfter = request.killAfter,
        ended = function(unit: sweepInParallel.Unit, outcome: SweepTypes.SeedOutcome?)
            left[unit.scenario] -= 1
            hostSeconds[unit.scenario] += if outcome then outcome.hostSeconds else 0
            if left[unit.scenario] == 0 then
                local spent = string.format("%.1f", hostSeconds[unit.scenario])
                request.say(`{unit.scenario}: {request.seeds} seeds, {spent} s of runs in the workers`)
            end
        end,
    })

    local byScenario: { [string]: { SweepTypes.SeedOutcome } } = {}
    for _, outcome in outcomes do
        local list = byScenario[outcome.scenario] or {}
        byScenario[outcome.scenario] = list
        table.insert(list, outcome)
    end
    local order: { [string]: number } = {}
    for index, scenario in request.scenarios do
        order[scenario.name] = index
        table.insert(summaries, summariseSeeds(scenario, request.adapter, byScenario[scenario.name] or {}))
    end
    table.sort(failed, function(a: SweepTypes.RunFailure, b: SweepTypes.RunFailure): boolean
        if a.scenario ~= b.scenario then
            return (order[a.scenario] or 0) < (order[b.scenario] or 0)
        end
        return a.seed < b.seed
    end)
    return summaries, failed
end

return runSweep
