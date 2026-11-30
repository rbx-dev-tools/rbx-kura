-- The summary of one scenario over seeds already run: the counts, the worst and median measures,
-- and the seeds to replay. The outcomes are folded in the order of their seeds, so the summary
-- does not depend on which process ran which seed, nor in what order they ended.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepTypes = require("./SweepTypes")
local median = require("./median")
local missingCapability = require("../scenarios/missingCapability")

local function summariseSeeds(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    outcomes: { SweepTypes.SeedOutcome }
): SweepTypes.ScenarioSummary
    local ordered = table.clone(outcomes)
    table.sort(ordered, function(a: SweepTypes.SeedOutcome, b: SweepTypes.SeedOutcome): boolean
        return a.seed < b.seed
    end)
    local summary: SweepTypes.ScenarioSummary = {
        scenario = scenario.name,
        adapter = adapter.name,
        seeds = #ordered,
        applicable = missingCapability(scenario, adapter) == nil,
        missing = missingCapability(scenario, adapter),
        violations = {},
        rules = {},
        failingSeeds = {},
        examples = {},
        maxStaleSeconds = 0,
        medianStaleSeconds = 0,
        staleSeeds = 0,
        maxDataLostSeconds = 0,
        medianDataLostSeconds = 0,
        maxDataLostActions = 0,
        itemsLost = 0,
        coinsDuplicated = 0,
        coinsDestroyed = 0,
        coinsInTransit = 0,
        loads = 0,
        loadFailures = 0,
        kicks = 0,
        maxLoadSeconds = 0,
        maxShutdownSeconds = 0,
        shutdownsKilled = 0,
        erroredWrites = 0,
        erroredWritesRecognised = 0,
        recognisesOwnWrite = false,
        releases = 0,
        releasesMisreported = 0,
        threadErrors = 0,
        virtualSeconds = 0,
        steps = 0,
    }
    if not summary.applicable then
        return summary
    end
    local stale: { number } = {}
    local lost: { number } = {}
    for _, outcome in ordered do
        local seed = outcome.seed
        local metrics = outcome.metrics
        local breached: { [string]: boolean } = {}
        for _, violation in outcome.violations do
            summary.violations[violation.id] = (summary.violations[violation.id] or 0) + 1
            if not breached[violation.id] then
                breached[violation.id] = true
                local seeds = summary.failingSeeds[violation.id] or {}
                summary.failingSeeds[violation.id] = seeds
                table.insert(seeds, seed)
            end
            local rule = `{violation.id}: {violation.rule}`
            summary.rules[rule] = (summary.rules[rule] or 0) + 1
            if summary.examples[rule] == nil then
                summary.examples[rule] =
                    `seed {seed}, t={string.format("%.1f", violation.t)}, {violation.server or "-"}: {violation.detail}`
            end
        end
        table.insert(stale, metrics.maxStaleSeconds)
        table.insert(lost, metrics.dataLostSeconds)
        if metrics.maxStaleSeconds > 0 then
            summary.staleSeeds += 1
        end
        summary.maxStaleSeconds = math.max(summary.maxStaleSeconds, metrics.maxStaleSeconds)
        summary.maxDataLostSeconds = math.max(summary.maxDataLostSeconds, metrics.dataLostSeconds)
        summary.maxDataLostActions = math.max(summary.maxDataLostActions, metrics.dataLostActions)
        summary.itemsLost += metrics.itemsLost
        summary.coinsDuplicated += metrics.coinsDuplicated
        summary.coinsDestroyed += metrics.coinsDestroyed
        summary.coinsInTransit += metrics.coinsInTransit
        summary.loads += metrics.loads
        summary.loadFailures += metrics.loadFailures
        summary.kicks += metrics.kicks
        summary.maxLoadSeconds = math.max(summary.maxLoadSeconds, metrics.maxLoadSeconds)
        summary.maxShutdownSeconds = math.max(summary.maxShutdownSeconds, metrics.maxShutdownSeconds)
        summary.shutdownsKilled += metrics.shutdownsKilled
        summary.erroredWrites += metrics.erroredWrites
        summary.erroredWritesRecognised += metrics.erroredWritesRecognised
        summary.recognisesOwnWrite = summary.recognisesOwnWrite or metrics.recognisesOwnWrite
        summary.releases += metrics.releases
        summary.releasesMisreported += metrics.releasesMisreported
        summary.threadErrors += metrics.threadErrors
        summary.virtualSeconds += outcome.seconds
        summary.steps += outcome.steps
    end
    summary.medianStaleSeconds = median(stale)
    summary.medianDataLostSeconds = median(lost)
    return summary
end

return summariseSeeds
