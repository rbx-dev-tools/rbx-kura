-- The scenarios of the transactions module. Run it from the repository root:
--
--   lune run transactions -- list
--   lune run transactions -- replay <scenario> <seed> [--library ours|naive]
--   lune run transactions -- sweep [--seeds <count>] [--from <seed>] [--scenario <name>] [--library ours|naive|both]
--   lune run transactions -- cost
--   lune run transactions -- capacity [--seeds <count>] [--renew <seconds>]
--   lune run transactions -- explore <scenario> [--seed <n>] [--library ours|naive] [--max-runs <n>]
--                                   [--seeds <count>] [--shrink]
--   lune run transactions -- replay <scenario> --tape <token> [--library ours|naive]
--
-- `replay` runs one scenario for one seed and prints the violations and the counts. `sweep` runs
-- the seeds of every scenario, or of the one given (20 by default, from seed 1), prints the
-- summary and writes it to `bench-out/`. With `ours`, the default, it exits with 1 on a breach;
-- with `naive` it exits with 1 when a scenario did NOT catch the naive transaction.
-- `cost` prints the writes of one trade by number of instances and of items (design 36.9).
-- `capacity` runs the short shutdown with no injected fault over a grid of records and players
-- (3 seeds each by default) and writes the table to `bench-out/capacity.md`, or
-- `capacity-renew<seconds>.md` with `--renew`, the renewal period of the servers.
-- `explore` runs the scenario once for every combination of its own small draws, the other streams
-- seeded by `--seed` (`bench/explore`, as `lune run bench -- explore`); `--seeds <count>` also runs
-- seeds 1 to <count> and tells which explored cases they met, `--shrink` shrinks the tape of the
-- first run that breached and prints the token `replay --tape` runs again.
--
-- The servers run on the core of the library, as the transfer scenarios do.
local TradeTypes = require("../bench/transactions/TradeTypes")
local checkTrades = require("../bench/transactions/checkTrades")
local createReplayPrng = require("../bench/sim/createReplayPrng")
local decodeTape = require("../bench/explore/decodeTape")
local exploreScenario = require("../bench/explore/exploreScenario")
local formatExplore = require("../bench/explore/formatExplore")
local formatTradeSweep = require("../bench/transactions/formatTradeSweep")
local fs = require("@lune/fs")
local measureCapacity = require("../bench/transactions/measureCapacity")
local measureTradeCost = require("../bench/transactions/measureTradeCost")
local meetCases = require("../bench/explore/meetCases")
local process = require("@lune/process")
local runTradeScenario = require("../bench/transactions/runTradeScenario")
local shrinkToToken = require("../bench/explore/shrinkToToken")
local stdio = require("@lune/stdio")
local sweepTrades = require("../bench/transactions/sweepTrades")
local tradeRunWith = require("../bench/explore/tradeRunWith")
local tradeScenarios = require("../bench/transactions/tradeScenarios")

local OUT = "bench-out"
local HOST = "core"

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

local function scenarioNamed(name: string): TradeTypes.Scenario
    for _, scenario in tradeScenarios do
        if scenario.name == name then
            return scenario
        end
    end
    return fail(`no scenario named {name}; try: lune run transactions -- list`)
end

local function libraries(): { TradeTypes.Library }
    local asked = options.library or "ours"
    if asked == "ours" then
        return { "ours" }
    elseif asked == "naive" then
        return { "naive" }
    elseif asked == "both" then
        return { "ours", "naive" }
    end
    return fail(`no library named {asked}: ours, naive or both`)
end

local command = positional[1]
if command == "list" then
    for _, scenario in tradeScenarios do
        local patterns = if #scenario.patterns > 0 then `; plays {table.concat(scenario.patterns, ", ")}` else ""
        stdio.write(`{scenario.name} ({table.concat(scenario.proves, ", ")}{patterns})\n    {scenario.summary}\n`)
    end
elseif command == "replay" then
    local tapeText = options.tape
    local token = if tapeText ~= nil then decodeTape(tapeText) else nil
    if tapeText ~= nil and token == nil then
        fail(`not a replay token: {tapeText}`)
    end
    local seed = if token ~= nil then token.seed else tonumber(positional[3])
    if positional[2] == nil or seed == nil then
        fail("usage: lune run transactions -- replay <scenario> <seed> | --tape <token> [--library ours|naive]")
    else
        local library: TradeTypes.Library = libraries()[1]
        local random = if token ~= nil then createReplayPrng(token.tape) else nil
        local result = runTradeScenario(scenarioNamed(positional[2]), library, seed, random)
        local report = checkTrades(result)
        stdio.write(`{result.scenario}, {library}, {HOST} host, seed {seed}: `)
        stdio.write(`{string.format("%.0f", result.seconds)} virtual seconds, {result.steps} steps\n`)
        for _, violation in report.violations do
            stdio.write(`  {violation.id}: {violation.rule}; {violation.detail}\n`)
        end
        stdio.write(`  violations: {#report.violations}\n`)
        stdio.write(
            `  trades {report.trades}, reported done {report.done}, failed {report.failed}, `
                .. `unresolved {report.unresolved}\n`
        )
        if report.counters["worlds.sent"] ~= nil then
            stdio.write(`  inbox legs sent between players and worlds {report.counters["worlds.sent"]}\n`)
        end
        if report.counters["shop.purchases"] ~= nil then
            local counters = report.counters
            stdio.write(
                `  purchases {counters["shop.purchases"]}, granted {counters["shop.granted"]}, `
                    .. `presented {counters["shop.presented"]}, applied to worlds {counters["shop.applied"]}, `
                    .. `redemptions {counters["shop.redemptions"]} (done {counters["shop.redeemed"]}, `
                    .. `failed {counters["shop.redeemFailed"]})\n`
            )
        end
        if report.counters["worlds.created"] ~= nil then
            stdio.write(
                `  worlds created {report.counters["worlds.created"]}, `
                    .. `empty world records {report.counters["worlds.empty"] or 0}\n`
            )
        end
        local measured: { string } = {}
        for name in report.counters do
            for _, prefix in { "load.", "shutdown.", "next.", "budget.", "core.", "saves." } do
                if string.sub(name, 1, #prefix) == prefix then
                    table.insert(measured, name)
                end
            end
        end
        table.sort(measured)
        for _, name in measured do
            stdio.write(`  {name} {string.format("%.4g", report.counters[name])}\n`)
        end
        for reason, times in report.refused do
            stdio.write(`  reported failed with "{reason}": {times}\n`)
        end
        process.exit(if #report.violations > 0 then 1 else 0)
    end
elseif command == "explore" then
    if positional[2] == nil then
        fail("usage: lune run transactions -- explore <scenario> [--seed <n>] [--max-runs <n>] [--seeds <count>]")
    end
    local scenario = scenarioNamed(positional[2])
    local library: TradeTypes.Library = libraries()[1]
    local seed = tonumber(options.seed or "1") or 1
    local seeds = tonumber(options.seeds or "0") or 0
    local started = os.clock()
    local runWith = tradeRunWith(scenario, library, seed)
    local report = exploreScenario(runWith, { maxRuns = tonumber(options["max-runs"]) })
    local cases = if seeds > 0
        then meetCases(seeds, function(other: number)
            return tradeRunWith(scenario, library, other)
        end)
        else nil
    local text = formatExplore(`{scenario.name}, {library}, seed {seed}`, report, cases)
    local breached, threw = false, false
    local first = nil
    for _, run in report.runs do
        breached = breached or #run.breaches > 0
        threw = threw or run.failure ~= nil
        first = first or if #run.breaches > 0 then run else nil
    end
    if options.shrink ~= nil and first ~= nil then
        local again = `lune run transactions -- replay {scenario.name} --library {library}`
        text ..= shrinkToToken(first.tape, seed, first.breaches[1], runWith, again)
    end
    text ..= `{string.format("%.1f", os.clock() - started)} s\n`
    local path = `{OUT}/explore-transactions-{library}-{scenario.name}-{seed}.md`
    fs.writeDir(OUT)
    fs.writeFile(path, text)
    stdio.write(`{text}written to {path}\n`)
    process.exit(if threw then 3 elseif breached then 1 else 0)
elseif command == "capacity" then
    local seeds = tonumber(options.seeds or "3") or 3
    local renew = if options.renew ~= nil then tonumber(options.renew) else nil
    local text = measureCapacity(seeds, function(line: string)
        stdio.write(line .. "\n")
    end, renew)
    local file = if renew ~= nil then `{OUT}/capacity-renew{renew}.md` else `{OUT}/capacity.md`
    fs.writeDir(OUT)
    fs.writeFile(file, text)
    stdio.write(`\n{text}\nwritten to {file}\n`)
    process.exit(0)
elseif command == "sweep" then
    local seeds = tonumber(options.seeds or "20") or 20
    local first = tonumber(options.from or "1") or 1
    local summaries: { TradeTypes.Summary } = {}
    local bad = false
    for _, scenario in tradeScenarios do
        if options.scenario == nil or options.scenario == scenario.name then
            for _, name in libraries() do
                -- Named again: one solver widens a literal read out of a list.
                local library: TradeTypes.Library = if name == "naive" then "naive" else "ours"
                local started = os.clock()
                local summary = sweepTrades(scenario, library, first, first + seeds - 1)
                table.insert(summaries, summary)
                if library == "ours" then
                    bad = bad or summary.breachedSeeds > 0
                else
                    bad = bad or summary.breachedSeeds == 0
                end
                stdio.write(
                    `{scenario.name}, {library}: {seeds} seeds in {string.format("%.1f", os.clock() - started)} s, `
                        .. `{summary.breachedSeeds} breached\n`
                )
            end
        end
    end
    local text = `Seeds {first} to {first + seeds - 1} of each scenario.\n\n{formatTradeSweep(summaries, HOST)}`
    local path = `{OUT}/sweep-transactions.md`
    fs.writeDir(OUT)
    fs.writeFile(path, text)
    stdio.write(`\n{text}\nwritten to {path}\n`)
    process.exit(if bad then 1 else 0)
elseif command == "cost" then
    -- The writes of one trade by instances and items (design 36.9), on the memory world.
    stdio.write("| Instances | Items | Record writes | Decision calls | Total |\n|---|---|---|---|---|\n")
    for instances = 2, 4 do
        for _, items in { 1, 10, 40 } do
            local counts, total = measureTradeCost(instances, items)
            local calls = 0
            local decision: { [string]: number } = counts["Players.decisions"] or {}
            for _, count in decision do
                calls += count
            end
            stdio.write(`| {instances} | {items} | {total - calls} | {calls} | {total} |\n`)
        end
    end
else
    fail(
        "usage: lune run transactions -- list | replay <scenario> <seed> [--library ours|naive] | "
            .. "capacity | cost | explore <scenario> [--seed <n>] [--max-runs <n>] [--seeds <count>] | "
            .. "sweep [--seeds <count>] [--from <seed>] [--scenario <name>] [--library ours|naive|both]"
    )
end
