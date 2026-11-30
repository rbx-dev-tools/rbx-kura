-- The fault-injection bench. Run it from the repository root:
--
--   lune run bench -- list
--   lune run bench -- replay <scenario> <seed> [--adapter <name>]
--   lune run bench -- sweep [--seeds <count>] [--adapter <name>] [--scenario <name>] [--cache off]
--   lune run bench -- fingerprint [--seeds <count>] [--adapter <name>] [--scenario <name>]
--
-- `replay` runs one scenario for one seed, prints the violations and the measures, and writes the
-- whole history to `bench-out/`. `sweep` runs the seeds 1 to <count> (20 by default) of every
-- scenario, or of the one given, prints the summary and writes it to `bench-out/`. The adapters
-- are `profilestore` (the default), `profilestore-60`, `naive`, `naive-transact` and
-- `naive-modules`. `--cache off` runs without the read cache of the servers, to tell what the cache
-- changes; its files are named `-nocache`. Exits with 1 on a breach. `fingerprint` takes the same
-- options as `sweep` and prints, for each run, the digests of its history and of its report
-- (`bench/sweep/fingerprintRun`), to tell that a change kept every run as it was.
local adapterFactories = require("../bench/adapters/adapterFactories")
local checkHistory = require("../bench/invariants/checkHistory")
local fingerprintRun = require("../bench/sweep/fingerprintRun")
local formatHistory = require("../bench/scenarios/formatHistory")
local formatSweep = require("../bench/scenarios/formatSweep")
local fs = require("@lune/fs")
local process = require("@lune/process")
local runScenario = require("../bench/scenarios/runScenario")
local scenarios = require("../bench/scenarios/scenarios")
local sortedKeys = require("../bench/game/sortedKeys")
local stdio = require("@lune/stdio")
local sweepScenario = require("../bench/scenarios/sweepScenario")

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

local function scenarioNamed(name: string)
    for _, scenario in scenarios do
        if scenario.name == name then
            return scenario
        end
    end
    return fail(`no scenario named {name}; try: lune run bench -- list`)
end

local adapterName = options.adapter or "profilestore"
local factory = adapterFactories[adapterName]
if factory == nil then
    fail(`no adapter named {adapterName}; the adapters are: {table.concat(sortedKeys(adapterFactories), ", ")}`)
end
local command = positional[1]
local cacheOff = options.cache == "off"
local suffix = if cacheOff then "-nocache" else ""

if command == "list" then
    for _, scenario in scenarios do
        stdio.write(`{scenario.name} ({table.concat(scenario.proves, ", ")})\n    {scenario.summary}\n`)
    end
elseif command == "replay" then
    local seed = tonumber(positional[3])
    if positional[2] == nil or seed == nil then
        fail("usage: lune run bench -- replay <scenario> <seed> [--adapter <name>]")
    else
        local result = runScenario(scenarioNamed(positional[2]), factory(), seed, { cacheOff = cacheOff })
        if not result.applicable then
            stdio.write(`{result.scenario}: not applicable, {result.adapter.name} has no {result.missing or "?"}\n`)
            process.exit(0)
        end
        local report = checkHistory(result)
        local path = `{OUT}/{adapterName}{suffix}-{result.scenario}-{seed}.history.txt`
        fs.writeDir(OUT)
        fs.writeFile(path, formatHistory(result))
        stdio.write(`{result.scenario}, {result.adapter.name}, seed {seed}: `)
        stdio.write(`{string.format("%.0f", result.seconds)} virtual seconds, {result.steps} steps\n`)
        for _, violation in report.violations do
            stdio.write(
                `  {violation.id} at {string.format("%.2f", violation.t)} on {violation.server or "-"}, `
                    .. `player {violation.user or "-"}: {violation.rule}; {violation.detail}\n`
            )
        end
        local metrics = report.metrics
        stdio.write(`  violations: {#report.violations}\n`)
        stdio.write(
            `  stale windows: {#metrics.staleWindows}, longest {string.format("%.1f", metrics.maxStaleSeconds)} s\n`
        )
        stdio.write(
            `  data lost: {string.format("%.1f", metrics.dataLostSeconds)} s of play, {metrics.dataLostActions} actions; `
                .. `{metrics.itemsLost} items lost\n`
        )
        stdio.write(`  coins duplicated {metrics.coinsDuplicated}, destroyed {metrics.coinsDestroyed}\n`)
        stdio.write(
            `  loads {metrics.loads}, failed {metrics.loadFailures}, slowest {string.format(
                "%.1f",
                metrics.maxLoadSeconds
            )} s\n`
        )
        stdio.write(`  history written to {path}\n`)
        process.exit(if #report.violations > 0 then 1 else 0)
    end
elseif command == "sweep" then
    local seeds = tonumber(options.seeds or "20") or 20
    local adapter = factory()
    local summaries = {}
    local breached = false
    for _, scenario in scenarios do
        if options.scenario == nil or options.scenario == scenario.name then
            local started = os.clock()
            local summary = sweepScenario(scenario, adapter, 1, seeds, { cacheOff = cacheOff })
            table.insert(summaries, summary)
            breached = breached or next(summary.violations) ~= nil
            stdio.write(
                `{scenario.name}: {seeds} seeds in {string.format("%.1f", os.clock() - started)} s, `
                    .. `{string.format("%.0f", summary.virtualSeconds)} virtual seconds\n`
            )
        end
    end
    local cache = if cacheOff then " Read cache off." else ""
    local text = `Adapter: {adapter.name}. Seeds 1 to {seeds} of each scenario.{cache}\n\n{formatSweep(summaries)}`
    local path = `{OUT}/sweep-{adapterName}{suffix}.md`
    fs.writeDir(OUT)
    fs.writeFile(path, text)
    stdio.write(`\n{text}\nwritten to {path}\n`)
    process.exit(if breached then 1 else 0)
elseif command == "fingerprint" then
    -- One line per run: scenario, seed, then the digests of its history and of its report.
    local seeds = tonumber(options.seeds or "20") or 20
    local adapter = factory()
    for _, scenario in scenarios do
        if options.scenario == nil or options.scenario == scenario.name then
            for seed = 1, seeds do
                local result = runScenario(scenario, adapter, seed, { cacheOff = cacheOff })
                if result.applicable then
                    stdio.write(`{scenario.name} {seed} {fingerprintRun(result, checkHistory(result))}\n`)
                end
            end
        end
    end
else
    fail("usage: lune run bench -- list | replay <scenario> <seed> | sweep | fingerprint [--seeds <count>]")
end
