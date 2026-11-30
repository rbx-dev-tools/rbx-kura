-- Runs one scenario for the seeds `first` to `last` against one adapter, checks every run, and
-- keeps the counts, the worst and median measures, and the seeds to replay.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SweepTypes = require("./SweepTypes")
local checkHistory = require("../invariants/checkHistory")
local median = require("./median")
local missingCapability = require("./missingCapability")
local runScenario = require("./runScenario")

local function sweepScenario(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    first: number,
    last: number,
    options: ScenarioTypes.RunOptions?
): SweepTypes.ScenarioSummary
    local summary: SweepTypes.ScenarioSummary = {
        scenario = scenario.name,
        adapter = adapter.name,
        seeds = last - first + 1,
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
        maxWriteShare = 0,
        maxServerWriteShare = 0,
        throttled = 0,
        virtualSeconds = 0,
        steps = 0,
    }
    if not summary.applicable then
        return summary
    end
    local stale: { number } = {}
    local lost: { number } = {}
    for seed = first, last do
        local result = runScenario(scenario, adapter, seed, options)
        local report = checkHistory(result)
        local metrics = report.metrics
        local breached: { [string]: boolean } = {}
        for _, violation in report.violations do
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
        summary.maxWriteShare = math.max(summary.maxWriteShare, metrics.writeShare)
        summary.maxServerWriteShare = math.max(summary.maxServerWriteShare, metrics.serverWriteShare)
        summary.throttled += metrics.throttled
        summary.virtualSeconds += result.seconds
        summary.steps += result.steps
    end
    summary.medianStaleSeconds = median(stale)
    summary.medianDataLostSeconds = median(lost)
    return summary
end

return sweepScenario
