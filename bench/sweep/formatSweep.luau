-- The summaries of a sweep as Markdown: one table of the scenarios, then for each scenario with
-- breaches the seeds to replay and one example of each breached rule.
local SweepTypes = require("./SweepTypes")
local sortedKeys = require("../game/sortedKeys")

local function seconds(value: number): string
    return string.format("%.1f", value)
end

local function percent(share: number): string
    return string.format("%.1f %%", share * 100)
end

local function violationsOf(summary: SweepTypes.ScenarioSummary): string
    local parts: { string } = {}
    for _, id in sortedKeys(summary.violations) do
        table.insert(parts, `{id} x{summary.violations[id]} ({#summary.failingSeeds[id]} seeds)`)
    end
    local stated = if #parts == 0 then "none" else table.concat(parts, ", ")
    local outside: { string } = {}
    for _, id in sortedKeys(summary.outside) do
        table.insert(outside, `{id} x{summary.outside[id]}`)
    end
    -- Breaches of what the mode does not promise (C3): shown, never a failure.
    return if #outside == 0 then stated else `{stated}; outside the mode: {table.concat(outside, ", ")}`
end

local function formatSweep(summaries: { SweepTypes.ScenarioSummary }): string
    local lines: { string } = {
        "| Scenario | Seeds | Violations | Stale window max / median (s) | Seeds with a stale window "
            .. "| Data lost max / median (s) | Items lost | Coins duplicated / destroyed | Failed loads | Slowest load (s) |",
        "|---|---|---|---|---|---|---|---|---|---|",
    }
    for _, summary in summaries do
        if summary.applicable then
            table.insert(
                lines,
                `| {summary.scenario} | {summary.seeds} | {violationsOf(summary)} | {seconds(summary.maxStaleSeconds)} / {seconds(
                    summary.medianStaleSeconds
                )} | {summary.staleSeeds} | {seconds(summary.maxDataLostSeconds)} / {seconds(
                    summary.medianDataLostSeconds
                )} | {summary.itemsLost} | {summary.coinsDuplicated} / {summary.coinsDestroyed} | {summary.loadFailures} of {summary.loads + summary.loadFailures} | {seconds(
                    summary.maxLoadSeconds
                )} |`
            )
        else
            table.insert(
                lines,
                `| {summary.scenario} | 0 | not applicable: the library has no {summary.missing or "such capability"} | | | | | | | |`
            )
        end
    end

    table.insert(lines, "")
    table.insert(lines, "Other measures, over all seeds:")
    table.insert(lines, "")
    table.insert(
        lines,
        "| Scenario | Slowest shutdown (s) | Shutdowns killed at 30 s | Writes landed but errored "
            .. "| Recognised later as its own | Releases landed but not reported saved | Kicks | Thread errors "
            .. "| Coins in transit | Records prepared at rest |"
    )
    table.insert(lines, "|---|---|---|---|---|---|---|---|---|---|")
    for _, summary in summaries do
        if summary.applicable then
            local recognised = if summary.recognisesOwnWrite
                then tostring(summary.erroredWritesRecognised)
                else "n/a (no lastSession in the record)"
            table.insert(
                lines,
                `| {summary.scenario} | {seconds(summary.maxShutdownSeconds)} | {summary.shutdownsKilled} | {summary.erroredWrites} | {recognised} | {summary.releasesMisreported} of {summary.releases} | {summary.kicks} | {summary.threadErrors} | {summary.coinsInTransit} | {summary.preparedAtRest} |`
            )
        end
    end

    local budgets: { string } = {}
    for _, summary in summaries do
        if summary.applicable and summary.maxWriteShare > 0 then
            table.insert(
                budgets,
                `| {summary.scenario} | {percent(summary.maxWriteShare)} | {percent(summary.maxServerWriteShare)} | {summary.throttled} |`
            )
        end
    end
    if #budgets > 0 then
        table.insert(lines, "")
        table.insert(lines, "Write budget taken by a server that only holds its records, largest over the seeds:")
        table.insert(lines, "")
        table.insert(lines, "| Scenario | Of the experience's writes | Of the server's requests | Throttled requests |")
        table.insert(lines, "|---|---|---|---|")
        table.move(budgets, 1, #budgets, #lines + 1, lines)
    end

    for _, summary in summaries do
        if next(summary.violations) ~= nil then
            table.insert(lines, "")
            table.insert(lines, `### {summary.scenario}`)
            table.insert(lines, "")
            for _, id in sortedKeys(summary.failingSeeds) do
                local seeds: { string } = {}
                for _, seed in summary.failingSeeds[id] do
                    table.insert(seeds, tostring(seed))
                end
                table.insert(lines, `- {id}, seeds to replay: {table.concat(seeds, " ")}`)
            end
            for _, rule in sortedKeys(summary.examples) do
                table.insert(lines, `- {rule}: x{summary.rules[rule]}, for example {summary.examples[rule]}`)
            end
        end
    end
    return table.concat(lines, "\n") .. "\n"
end

return formatSweep
