-- Runs one transfer scenario for the seeds `first` to `last`, checks every run, and keeps the
-- counts and the seeds to replay.
local TransferTypes = require("./TransferTypes")
local checkTransfers = require("./checkTransfers")
local runTransferScenario = require("./runTransferScenario")

export type Summary = {
    scenario: string,
    seeds: number,
    -- Violations over all seeds, by requirement id, and the seeds in which each id was breached.
    violations: { [string]: number },
    failingSeeds: { [string]: { number } },
    -- One example of each breached rule, with the seed to replay.
    examples: { [string]: string },
    -- Over all seeds: transfers started and not refused at once, those reported done, those
    -- still on their way at the end, the entries parked, and the records.
    transfers: number,
    delivered: number,
    inTransit: number,
    parked: number,
    records: number,
    -- Transfers refused at once, by reason, and what the servers counted, over all seeds.
    refused: { [string]: number },
    counters: { [string]: number },
    virtualSeconds: number,
    steps: number,
}

local function sweepTransfers(scenario: TransferTypes.Scenario, first: number, last: number): Summary
    local summary: Summary = {
        scenario = scenario.name,
        seeds = last - first + 1,
        violations = {},
        failingSeeds = {},
        examples = {},
        transfers = 0,
        delivered = 0,
        inTransit = 0,
        parked = 0,
        records = 0,
        refused = {},
        counters = {},
        virtualSeconds = 0,
        steps = 0,
    }
    for seed = first, last do
        local result = runTransferScenario(scenario, seed)
        local report = checkTransfers(result)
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
            if summary.examples[rule] == nil then
                summary.examples[rule] = `seed {seed}: {violation.detail}`
            end
        end
        summary.transfers += report.transfers
        summary.delivered += report.delivered
        summary.inTransit += report.inTransit
        summary.parked += report.parked
        summary.records += report.records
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

return sweepTransfers
