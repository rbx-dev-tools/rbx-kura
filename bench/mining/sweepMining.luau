-- Runs the mining scenario with one library for the seeds `first` to `last`, checks every run,
-- and keeps the counts and the seeds to replay. `progress`, when given, is told after each seed.
local MiningTypes = require("./MiningTypes")
local runMiningScenario = require("./runMiningScenario")

local function sweepMining(
    library: MiningTypes.Library,
    first: number,
    last: number,
    progress: ((seed: number, result: MiningTypes.RunResult) -> ())?
): MiningTypes.Summary
    local summary: MiningTypes.Summary = {
        library = library,
        seeds = last - first + 1,
        breachedSeeds = 0,
        violations = {},
        failingSeeds = {},
        examples = {},
        counters = {},
        writes = {},
        playMinutes = 0,
    }
    for seed = first, last do
        local result = runMiningScenario(library, seed)
        if #result.violations > 0 then
            summary.breachedSeeds += 1
        end
        local breached: { [string]: boolean } = {}
        for _, violation in result.violations do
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
        for name, amount in result.counters do
            summary.counters[name] = (summary.counters[name] or 0) + amount
        end
        local layout = result.renewals
        local renewals = `renew.{layout.players}-{layout.worlds}-{layout.regions}`
        summary.counters[renewals] = (summary.counters[renewals] or 0) + 1
        for store, count in result.writes do
            summary.writes[store] = (summary.writes[store] or 0) + count
        end
        summary.playMinutes += result.playMinutes
        if progress ~= nil then
            progress(seed, result)
        end
    end
    return summary
end

return sweepMining
