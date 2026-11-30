-- The summary of a transfer sweep as Markdown: one line per scenario, what the runs went through
-- (refusals by reason, what the servers counted), then the breached rules with a seed to replay.
local sortedKeys = require("../game/sortedKeys")
local sweepTransfers = require("./sweepTransfers")

local function counts(values: { [string]: number }): string
    local parts: { string } = {}
    for _, name in sortedKeys(values) do
        table.insert(parts, `{name} {string.format("%d", values[name])}`)
    end
    return if #parts > 0 then table.concat(parts, ", ") else "none"
end

local function formatTransferSweep(summaries: { sweepTransfers.Summary }, host: string): string
    local lines: { string } = {
        `# Transfer scenarios on the {host} host`,
        "",
        "| Scenario | Seeds | Violations | Transfers | Reported done | On their way at rest | Parked | Virtual hours |",
        "|---|---|---|---|---|---|---|---|",
    }
    local covered: { string } = {}
    local examples: { string } = {}
    for _, summary in summaries do
        local breached: { string } = {}
        for _, id in sortedKeys(summary.violations) do
            local seeds: { string } = {}
            for _, seed in summary.failingSeeds[id] do
                table.insert(seeds, string.format("%d", seed))
            end
            table.insert(breached, `{id} x{summary.violations[id]} (seeds {table.concat(seeds, " ")})`)
        end
        local hours = string.format("%.1f", summary.virtualSeconds / 3600)
        local row = {
            summary.scenario,
            string.format("%d", summary.seeds),
            if #breached > 0 then table.concat(breached, ", ") else "none",
            string.format("%d", summary.transfers),
            string.format("%d", summary.delivered),
            string.format("%d", summary.inTransit),
            string.format("%d", summary.parked),
            hours,
        }
        table.insert(lines, `| {table.concat(row, " | ")} |`)
        table.insert(covered, `- {summary.scenario}: refused at once: {counts(summary.refused)}.`)
        table.insert(covered, `  Counted by the servers: {counts(summary.counters)}.`)
        for _, rule in sortedKeys(summary.examples) do
            table.insert(examples, `- {summary.scenario}, {rule}: {summary.examples[rule]}`)
        end
    end
    table.insert(lines, "")
    table.insert(lines, "What the runs went through:")
    table.insert(lines, "")
    table.move(covered, 1, #covered, #lines + 1, lines)
    if #examples > 0 then
        table.insert(lines, "")
        table.insert(lines, "Breached rules, with a seed to replay:")
        table.insert(lines, "")
        table.move(examples, 1, #examples, #lines + 1, lines)
    end
    return table.concat(lines, "\n") .. "\n"
end

return formatTransferSweep
