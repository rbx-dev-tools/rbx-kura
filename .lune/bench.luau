-- The fault-injection bench. Run it from the repository root:
--
--   lune run bench -- list
--   lune run bench -- replay <scenario> <seed> [--adapter <name>]
--   lune run bench -- sweep [--quick] [--expected] [--seeds <count>] [--jobs <count>]
--                           [--adapter <name>] [--scenario <name>] [--cache off]
--                           [--lune <program>] [--run-seconds <seconds>] [--run-mb <megabytes>]
--   lune run bench -- fingerprint [--seeds <count>] [--adapter <name>] [--scenario <name>]
--
-- `replay` runs one scenario for one seed, prints the violations and the measures, and writes the
-- whole history to `bench-out/`. `sweep` runs the seeds 1 to <count> (40 by default) of every
-- scenario, or of the one given, prints the summary and writes it to `bench-out/`; `--quick` is
-- the tier for development and CI, 5 seeds of the scenarios of `SweepFormat.QUICK_SCENARIOS`. The
-- seeds are split over `--jobs` worker processes (one per core, at most 8, by default; 1 runs
-- them in this process), started with `--lune` (else `$LUNE`, else the binary rokit installed,
-- else `lune` on the path), and capped to what the free memory holds at `--run-mb` each; the
-- report is the same byte for byte. Each run may take `--run-seconds` of real time and `--run-mb`
-- of heap before it is abandoned. The adapters are those of `adapterFactories`: `profilestore`
-- (the default), `profilestore-60`, `naive`, `naive-transact`, `naive-modules`, and the core,
-- `playerdata`, `playerdata-unlocked`, `playerdata-unfrozen`, `playerdata-modules`,
-- `playerdata-renew20` and `playerdata-renew30`. `--cache off` runs without the
-- read cache of the servers, to tell what the cache changes; its files are named `-nocache`.
-- Exits with 1 on a breach, 3 when a run failed (it is listed, and left out of the summaries) or
-- when the bench itself raised an error, and 2 when the command is refused. With `--expected`, a
-- breach that `bench/sweep/ExpectedBreachFormat.luau` lists for the adapter (the baselines only)
-- is reported and exits with 0: only a breach outside that list exits with 1, which is what CI
-- fails on.
-- `fingerprint` prints, for each run, the digests of its history and of its report
-- (`bench/sweep/fingerprintRun`), to tell that a change kept every run as it was. `worker` is
-- what a sweep starts: `bench/sweep/runWorker`.
local ScenarioTypes = require("../bench/scenarios/ScenarioTypes")
local SimFormat = require("../bench/sim/SimFormat")
local SweepFormat = require("../bench/sweep/SweepFormat")
local adapterFactories = require("../bench/adapters/adapterFactories")
local capJobs = require("../bench/sweep/capJobs")
local checkHistory = require("../bench/invariants/checkHistory")
local defaultJobs = require("../bench/sweep/defaultJobs")
local describeFailure = require("../bench/sweep/describeFailure")
local fingerprintRun = require("../bench/sweep/fingerprintRun")
local formatHistory = require("../bench/scenarios/formatHistory")
local formatSweep = require("../bench/sweep/formatSweep")
local freeMemoryMB = require("../bench/sweep/freeMemoryMB")
local fs = require("@lune/fs")
local isStated = require("../bench/scenarios/isStated")
local luneProgram = require("../bench/sweep/luneProgram")
local process = require("@lune/process")
local runScenario = require("../bench/scenarios/runScenario")
local runSweep = require("../bench/sweep/runSweep")
local runWorker = require("../bench/sweep/runWorker")
local safeRun = require("../src/libraries/safeRun")
local scenarioNamed = require("../bench/scenarios/scenarioNamed")
local scenarios = require("../bench/scenarios/scenarios")
local sortedKeys = require("../bench/game/sortedKeys")
local stdio = require("@lune/stdio")
local unexpectedBreaches = require("../bench/sweep/unexpectedBreaches")

local OUT = "bench-out"
-- The options that take no value.
local FLAGS: { [string]: boolean } = { ["--quick"] = true, ["--expected"] = true }

local positional: { string } = {}
local options: { [string]: string } = {}
local index = 1
while index <= #process.args do
    local argument = process.args[index]
    if FLAGS[argument] then
        options[string.sub(argument, 3)] = "on"
        index += 1
    elseif string.sub(argument, 1, 2) == "--" and #argument > 2 then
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

local function scenarioOrFail(name: string): ScenarioTypes.Scenario
    return scenarioNamed(name) or fail(`no scenario named {name}; try: lune run bench -- list`)
end

local adapterName = options.adapter or "profilestore"
local factory = adapterFactories[adapterName]
if factory == nil then
    fail(`no adapter named {adapterName}; the adapters are: {table.concat(sortedKeys(adapterFactories), ", ")}`)
end
local command = positional[1]
local cacheOff = options.cache == "off"
local suffix = if cacheOff then "-nocache" else ""
-- What each run may take of the host, for every command: the one default unless given.
local limits: ScenarioTypes.RunLimits = {
    seconds = tonumber(options["run-seconds"]) or SimFormat.RUN_LIMITS.seconds,
    heapMB = tonumber(options["run-mb"]) or SimFormat.RUN_LIMITS.heapMB,
}
local runOptions: ScenarioTypes.RunOptions = { cacheOff = cacheOff, limits = limits }

-- The command itself. An error the bench raises exits with 3, as a run that crashed: Lune exits
-- with 1 for it, the code of a breach, which the check workflow lets through on purpose.
local function main()
    if command == "list" then
        for _, scenario in scenarios do
            stdio.write(`{scenario.name} ({table.concat(scenario.proves, ", ")})\n    {scenario.summary}\n`)
        end
    elseif command == "replay" then
        local seed = tonumber(positional[3])
        if positional[2] == nil or seed == nil then
            fail("usage: lune run bench -- replay <scenario> <seed> [--adapter <name>]")
        else
            local adapter = factory()
            local result = runScenario(scenarioOrFail(positional[2]), adapter, seed, runOptions)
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
            local stated = 0
            for _, violation in report.violations do
                local within = isStated(adapter, violation.id)
                stated += if within then 1 else 0
                local outside = if within then "" else " (outside the mode)"
                stdio.write(
                    `  {violation.id} at {string.format("%.2f", violation.t)} on {violation.server or "-"}, `
                        .. `player {violation.user or "-"}: {violation.rule}; {violation.detail}{outside}\n`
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
            if metrics.writeShare > 0 then
                stdio.write(
                    string.format(
                        "  write budget taken while holding: %.1f %% of the experience, %.1f %% of the server; %d throttled\n",
                        metrics.writeShare * 100,
                        metrics.serverWriteShare * 100,
                        metrics.throttled
                    )
                )
            end
            stdio.write(`  history written to {path}\n`)
            process.exit(if stated > 0 then 1 else 0)
        end
    elseif command == "sweep" then
        local quick = options.quick ~= nil
        local seeds = tonumber(options.seeds) or (if quick then SweepFormat.QUICK_SEEDS else SweepFormat.FULL_SEEDS)
        local asked = tonumber(options.jobs) or defaultJobs()
        -- Every worker may reach its heap limit at once: no more of them than the free memory holds.
        local jobs = if asked > 1 then capJobs(asked, limits.heapMB, freeMemoryMB()) else asked
        if jobs < asked then
            stdio.write(`{jobs} workers instead of {asked}: the free memory holds no more at {limits.heapMB} MB each\n`)
        end
        local chosen = {}
        for _, scenario in scenarios do
            local inTier = not quick or table.find(SweepFormat.QUICK_SCENARIOS, scenario.name) ~= nil
            if inTier and (options.scenario == nil or options.scenario == scenario.name) then
                table.insert(chosen, scenario)
            end
        end
        if #chosen == 0 then
            fail(`no scenario to sweep; try: lune run bench -- list`)
        end
        local adapter = factory()
        local started = os.clock()
        local summaries, failures = runSweep({
            adapterName = adapterName,
            adapter = adapter,
            scenarios = chosen,
            seeds = seeds,
            cacheOff = cacheOff,
            limits = limits,
            jobs = jobs,
            lune = luneProgram(options.lune),
            killAfter = limits.seconds + SweepFormat.KILL_GRACE_SECONDS,
            say = function(line: string)
                stdio.write(line .. "\n")
            end,
        })
        local breached = false
        for _, summary in summaries do
            breached = breached or next(summary.violations) ~= nil
        end
        local cache = if cacheOff then " Read cache off." else ""
        local tier = if quick then " of the quick tier" else ""
        local text =
            `Adapter: {adapter.name}. Seeds 1 to {seeds} of each scenario{tier}.{cache}\n\n{formatSweep(summaries)}`
        if options.expected ~= nil then
            -- Only a breach the list of the baselines does not hold fails the sweep.
            local unexpected = unexpectedBreaches(adapterName, summaries)
            breached = #unexpected > 0
            local lines = { `\n{#unexpected} breaches outside bench/sweep/ExpectedBreachFormat.luau:\n` }
            for _, breach in unexpected do
                local seedList = table.concat(breach.seeds, " ")
                table.insert(lines, `- {breach.scenario}, {breach.requirement}, seeds {seedList}`)
            end
            text ..= table.concat(lines, "\n") .. "\n"
        end
        if #failures > 0 then
            local lines = { `\n{#failures} runs failed and are in no summary above:\n` }
            for _, failure in failures do
                table.insert(
                    lines,
                    `- {failure.scenario}, seed {failure.seed}, {failure.kind}: {describeFailure(failure)}`
                )
            end
            text ..= table.concat(lines, "\n") .. "\n"
        end
        local path = `{OUT}/sweep-{adapterName}{suffix}{if quick then "-quick" else ""}.md`
        fs.writeDir(OUT)
        fs.writeFile(path, text)
        local mode = if jobs > 1 then `{jobs} workers` else "one process"
        stdio.write(`\n{text}\nwritten to {path}; {string.format("%.1f", os.clock() - started)} s with {mode}\n`)
        process.exit(if #failures > 0 then 3 elseif breached then 1 else 0)
    elseif command == "worker" then
        -- Started by a sweep, never by hand: see bench/sweep/runWorker.
        runWorker(factory(), runOptions, function(): string?
            return stdio.readLine()
        end, function(line: string)
            stdio.write(line .. "\n")
        end)
        process.exit(0)
    elseif command == "fingerprint" then
        -- One line per run: scenario, seed, then the digests of its history and of its report.
        local seeds = tonumber(options.seeds) or SweepFormat.FULL_SEEDS
        local adapter = factory()
        for _, scenario in scenarios do
            if options.scenario == nil or options.scenario == scenario.name then
                for seed = 1, seeds do
                    local result = runScenario(scenario, adapter, seed, runOptions)
                    if result.applicable then
                        stdio.write(`{scenario.name} {seed} {fingerprintRun(result, checkHistory(result))}\n`)
                    end
                end
            end
        end
    else
        fail("usage: lune run bench -- list | replay <scenario> <seed> | sweep | fingerprint [--seeds <count>]")
    end
end

local failure = safeRun(main)
if failure ~= nil then
    stdio.ewrite(`the bench raised an error: {failure.traceback}\n`)
    process.exit(3)
end
