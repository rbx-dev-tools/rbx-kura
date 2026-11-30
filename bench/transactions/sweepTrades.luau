-- Runs one transaction scenario with one library for the seeds `first` to `last`, checks every
-- run, and keeps the counts and the seeds to replay.
local TradeTypes = require("./TradeTypes")
local checkTrades = require("./checkTrades")
local runTradeScenario = require("./runTradeScenario")

export type Summary = {
    scenario: string,
    library: TradeTypes.Library,
    seeds: number,
    -- Violations over all seeds, by requirement id, and the seeds in which each id was breached.
    violations: { [string]: number },
    failingSeeds: { [string]: { number } },
    -- Seeds with at least one violation.
    breachedSeeds: number,
    -- One example of each breached rule, with the seed to replay.
    examples: { [string]: string },
    trades: number,
    done: number,
    failed: number,
    unresolved: number,
    -- Trades whose result never settled: the server that coordinated them stopped.
    silent: number,
    refused: { [string]: number },
    counters: { [string]: number },
    virtualSeconds: number,
    steps: number,
}

local function sweepTrades(
    scenario: TradeTypes.Scenario,
    library: TradeTypes.Library,
    first: number,
    last: number
): Summary
    local summary: Summary = {
        scenario = scenario.name,
        library = library,
        seeds = last - first + 1,
        violations = {},
        failingSeeds = {},
        breachedSeeds = 0,
        examples = {},
        trades = 0,
        done = 0,
        failed = 0,
        unresolved = 0,
        silent = 0,
        refused = {},
        counters = {},
        virtualSeconds = 0,
        steps = 0,
    }
    for seed = first, last do
        local result = runTradeScenario(scenario, library, seed)
        local report = checkTrades(result)
        local breached: { [string]: boolean } = {}
        if #report.violations > 0 then
            summary.breachedSeeds += 1
        end
        for _, violation in report.violations do
            summary.violations[violation.id] = (summary.violations[violation.id] or 0) + 1
            if not breached[violation.id] then
                breached[violation.id] = true
                local seeds = summary.failingSeeds[violation.id] or {}
                summary.failingSeeds[violation.id] = seeds
                table.insert(seeds, seed)
            end
            local rule = `{violation.id}: {violation.rule}`
            if summary.examples[rule] == nil then
                summary.examples[rule] = `seed {seed}: {violation.detail}`
            end
        end
        summary.trades += report.trades
        summary.done += report.done
        summary.failed += report.failed
        summary.unresolved += report.unresolved
        summary.silent += report.silent
        for reason, times in report.refused do
            summary.refused[reason] = (summary.refused[reason] or 0) + times
        end
        for name, amount in report.counters do
            summary.counters[name] = (summary.counters[name] or 0) + amount
        end
        summary.virtualSeconds += result.seconds
        summary.steps += result.steps
    end
    return summary
end

return sweepTrades
