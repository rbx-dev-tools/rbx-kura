-- The summary of a sweep of the mining scenario, as Markdown: the seeds breached by rule, an
-- example of each, what the players did, and the writes a minute of play by store.
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")

local function sortedKeys<V>(map: { [string]: V }): { string }
    local keys: { string } = {}
    for key in map do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

local function formatMiningSweep(summary: MiningTypes.Summary): string
    local lines: { string } = {
        `## miningCommit, {summary.library}, {summary.seeds} seeds`,
        "",
        `Seeds with a violation: {summary.breachedSeeds} of {summary.seeds}.`,
        "",
    }
    for _, id in sortedKeys(summary.violations) do
        local seeds: { string } = {}
        for _, seed in summary.failingSeeds[id] do
            table.insert(seeds, tostring(seed))
        end
        table.insert(lines, `- {id}: {summary.violations[id]} violations, seeds {table.concat(seeds, ", ")}`)
    end
    for _, rule in sortedKeys(summary.examples) do
        table.insert(lines, `- {rule} ({summary.examples[rule]})`)
    end
    table.insert(lines, "")
    table.insert(lines, "| Counter | Total |")
    table.insert(lines, "|---|---|")
    for _, name in sortedKeys(summary.counters) do
        table.insert(lines, `| {name} | {summary.counters[name]} |`)
    end
    table.insert(lines, "")
    local minutes = summary.playMinutes
    local players = #MiningFormat.USERS
    table.insert(lines, `Minutes of play: {string.format("%.1f", minutes)}, {players} players a server.`)
    table.insert(lines, "")
    table.insert(lines, "| Store | Writes | A minute of play | A minute per player |")
    table.insert(lines, "|---|---|---|---|")
    for _, store in sortedKeys(summary.writes) do
        local writes = summary.writes[store]
        local perMinute = if minutes > 0 then writes / minutes else 0
        table.insert(
            lines,
            `| {store} | {writes} | {string.format("%.1f", perMinute)} | {string.format("%.1f", perMinute / players)} |`
        )
    end
    return table.concat(lines, "\n") .. "\n"
end

return formatMiningSweep
