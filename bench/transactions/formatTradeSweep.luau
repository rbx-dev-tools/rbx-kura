-- The summary of a sweep of the transaction scenarios, as Markdown: one line per scenario and
-- library, then the breached rules with a seed to replay each.
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")

local function sortedKeys<V>(map: { [string]: V }): { string }
    local keys: { string } = {}
    for key in map do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

local function formatTradeSweep(summaries: { TradeTypes.Summary }, host: string): string
    local lines: { string } = {
        `Host: {host}.`,
        "",
        "| Scenario | Library | Seeds | Seeds breached | Violations | Trades | Done | Failed | Unresolved | Never told |",
        "|---|---|---|---|---|---|---|---|---|---|",
    }
    for _, summary in summaries do
        local breached: { string } = {}
        for _, id in sortedKeys(summary.violations) do
            table.insert(breached, `{id} x{summary.violations[id]}`)
        end
        table.insert(
            lines,
            `| {summary.scenario} | {summary.library} | {summary.seeds} | {summary.breachedSeeds} | `
                .. `{if #breached > 0 then table.concat(breached, ", ") else "none"} | {summary.trades} | `
                .. `{summary.done} | {summary.failed} | {summary.unresolved} | {summary.silent} |`
        )
    end
    for _, summary in summaries do
        if next(summary.violations) ~= nil then
            table.insert(lines, "")
            table.insert(lines, `**{summary.scenario}, {summary.library}**`)
            table.insert(lines, "")
            for _, id in sortedKeys(summary.failingSeeds) do
                local seeds: { string } = {}
                for _, seed in summary.failingSeeds[id] do
                    table.insert(seeds, string.format("%d", seed))
                end
                table.insert(lines, `- {id}, seeds {table.concat(seeds, ", ")}`)
            end
            for _, rule in sortedKeys(summary.examples) do
                table.insert(lines, `- {rule}; {summary.examples[rule]}`)
            end
        end
    end
    -- What the shutdown stories measure, per scenario: `.max` the largest of the seeds, the others
    -- summed over them.
    for _, summary in summaries do
        local measured: { string } = {}
        for _, name in sortedKeys(summary.counters) do
            for _, prefix in TradeFormat.MEASURED do
                if string.sub(name, 1, #prefix) == prefix then
                    table.insert(measured, `{name} {string.format("%.4g", summary.counters[name])}`)
                end
            end
        end
        if #measured > 0 then
            table.insert(lines, "")
            table.insert(lines, `**{summary.scenario}, {summary.library}**: {table.concat(measured, ", ")}`)
        end
    end
    table.insert(lines, "")
    table.insert(
        lines,
        "Counters of the modules, worlds created and purchases, over all seeds of the runs with `ours`:"
    )
    table.insert(lines, "")
    local counters: { [string]: number } = {}
    local refused: { [string]: number } = {}
    for _, summary in summaries do
        if summary.library == "ours" then
            for name, amount in summary.counters do
                local prefix = string.match(name, "^(%a+)%.")
                if prefix == "transactions" or prefix == "worlds" or prefix == "shop" or prefix == "receipts" then
                    counters[name] = (counters[name] or 0) + amount
                end
            end
            for reason, times in summary.refused do
                refused[reason] = (refused[reason] or 0) + times
            end
        end
    end
    for _, name in sortedKeys(counters) do
        table.insert(lines, `- {name}: {counters[name]}`)
    end
    for _, reason in sortedKeys(refused) do
        table.insert(lines, `- reported failed with "{reason}": {refused[reason]}`)
    end
    return table.concat(lines, "\n") .. "\n"
end

return formatTradeSweep
