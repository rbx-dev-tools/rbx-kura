-- The mining scenario (`miningCommit`): terrain regions as Kura records, the blocks players mine
-- and place committed with their items in one trade. Run it from the repository root:
--
--   lune run mining -- replay <seed> [--library ours|naive]
--   lune run mining -- sweep [--seeds <count>] [--from <seed>] [--library ours|naive|both]
--   lune run mining -- cost
--
-- `replay` runs one seed and prints the violations and the counts. `sweep` runs the seeds (40 by
-- default, from seed 1), prints the summary, one line a seed on the way, and writes it to
-- `bench-out/`. With `ours`, the default, it exits with 1 on a breach; with `naive` it exits
-- with 1 when the scenario did NOT catch the naive pattern. `cost` prints the writes a minute of
-- the pattern by store, for one and three players mining a region, with commits every 10 or 30 s.
local MiningTypes = require("../bench/mining/MiningTypes")
local formatMiningSweep = require("../bench/mining/formatMiningSweep")
local fs = require("@lune/fs")
local measureMiningCost = require("../bench/mining/measureMiningCost")
local process = require("@lune/process")
local runMiningScenario = require("../bench/mining/runMiningScenario")
local stdio = require("@lune/stdio")
local sweepMining = require("../bench/mining/sweepMining")

local OUT = "bench-out"

local positional: { string } = {}
local options: { [string]: string } = {}
local index = 1
while index <= #process.args do
    local argument = process.args[index]
    if string.sub(argument, 1, 2) == "--" and #argument > 2 then
        options[string.sub(argument, 3)] = process.args[index + 1] or ""
        index += 2
    else
        if argument ~= "--" then
            table.insert(positional, argument)
        end
        index += 1
    end
end

local function fail(message: string): never
    stdio.ewrite(message .. "\n")
    return process.exit(2)
end

local OURS: MiningTypes.Library = "ours"
local NAIVE: MiningTypes.Library = "naive"

local function libraries(): { MiningTypes.Library }
    local asked = options.library or "ours"
    if asked == "ours" then
        return { OURS }
    elseif asked == "naive" then
        return { NAIVE }
    elseif asked == "both" then
        return { OURS, NAIVE }
    end
    return fail(`no library named {asked}: ours, naive or both`)
end

local command = positional[1]
if command == "replay" then
    local seed = tonumber(positional[2])
    if seed == nil then
        fail("usage: lune run mining -- replay <seed> [--library ours|naive]")
    else
        local library: MiningTypes.Library = libraries()[1]
        local result = runMiningScenario(library, seed)
        local layout = result.renewals
        stdio.write(`miningCommit, {library}, seed {seed}: {string.format("%.0f", result.seconds)} virtual seconds, `)
        stdio.write(`renewals {layout.players}/{layout.worlds}/{layout.regions} s\n`)
        for _, violation in result.violations do
            stdio.write(`  {violation.id}: {violation.rule}; {violation.detail}\n`)
        end
        stdio.write(`  violations: {#result.violations}\n`)
        local names: { string } = {}
        for name in result.counters do
            table.insert(names, name)
        end
        table.sort(names)
        for _, name in names do
            stdio.write(`  {name} {result.counters[name]}\n`)
        end
        process.exit(if #result.violations > 0 then 1 else 0)
    end
elseif command == "sweep" then
    local seeds = tonumber(options.seeds or "40") or 40
    local from = tonumber(options.from or "1") or 1
    local bad = false
    local texts: { string } = {}
    for _, name in libraries() do
        local library: MiningTypes.Library = if name == "naive" then "naive" else "ours"
        local summary = sweepMining(
            library,
            from,
            from + seeds - 1,
            function(seed: number, result: MiningTypes.RunResult)
                stdio.write(`{library} seed {seed}: {#result.violations} violations\n`)
            end
        )
        table.insert(texts, formatMiningSweep(summary))
        if library == "ours" then
            bad = bad or summary.breachedSeeds > 0
        else
            bad = bad or summary.breachedSeeds == 0
        end
    end
    local text = table.concat(texts, "\n")
    fs.writeDir(OUT)
    local path = `{OUT}/mining-{options.library or "ours"}.md`
    fs.writeFile(path, text)
    stdio.write(`\n{text}\nwritten to {path}\n`)
    process.exit(if bad then 1 else 0)
elseif command == "cost" then
    stdio.write("| Players | Commit every | players | players.decisions | regions.world | worlds.world | Total |\n")
    stdio.write("|---|---|---|---|---|---|---|\n")
    for _, players in { 1, 3 } do
        for _, commitSeconds in { 0, 10, 30 } do
            local perMinute = measureMiningCost(players, commitSeconds)
            local cells: { string } = {}
            local total = 0
            for _, store in { "players", "players.decisions", "regions.world", "worlds.world" } do
                local writes = perMinute[store] or 0
                total += writes
                table.insert(cells, string.format("%.1f", writes))
            end
            local every = if commitSeconds > 0 then `{commitSeconds} s` else "nobody mines"
            stdio.write(`| {players} | {every} | {table.concat(cells, " | ")} | {string.format("%.1f", total)} |\n`)
        end
    end
    process.exit(0)
else
    fail(
        "usage: lune run mining -- replay <seed> [--library ours|naive] | cost | "
            .. "sweep [--seeds <count>] [--from <seed>] [--library ours|naive|both]"
    )
end
