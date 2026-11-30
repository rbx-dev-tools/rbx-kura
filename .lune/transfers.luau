-- The scenarios of the transfers module and of the dropped items. Run it from the repository root:
--
--   lune run transfers -- list
--   lune run transfers -- replay <scenario> <seed>
--   lune run transfers -- sweep [--seeds <count>] [--scenario <name>]
--
-- `replay` runs one scenario for one seed and prints the violations and the counts. `sweep` runs
-- the seeds 1 to <count> (20 by default) of every scenario, or of the one given, prints the
-- summary and writes it to `bench-out/`. Exits with 1 on a breach.
--
-- Every server runs the core of the library (`src/core`) with the transfers and the dropped items
-- built on it.
local checkTransfers = require("../bench/transfers/checkTransfers")
local formatTransferSweep = require("../bench/transfers/formatTransferSweep")
local fs = require("@lune/fs")
local process = require("@lune/process")
local runTransferScenario = require("../bench/transfers/runTransferScenario")
local stdio = require("@lune/stdio")
local sweepTransfers = require("../bench/transfers/sweepTransfers")
local transferScenarios = require("../bench/transfers/transferScenarios")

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

local function scenarioNamed(name: string)
    for _, scenario in transferScenarios do
        if scenario.name == name then
            return scenario
        end
    end
    return fail(`no scenario named {name}; try: lune run transfers -- list`)
end

local command = positional[1]
if command == "list" then
    for _, scenario in transferScenarios do
        stdio.write(`{scenario.name} ({table.concat(scenario.proves, ", ")})\n    {scenario.summary}\n`)
    end
elseif command == "replay" then
    local seed = tonumber(positional[3])
    if positional[2] == nil or seed == nil then
        fail("usage: lune run transfers -- replay <scenario> <seed>")
    else
        local result = runTransferScenario(scenarioNamed(positional[2]), seed)
        local report = checkTransfers(result)
        stdio.write(`{result.scenario}, {HOST} host, seed {seed}: `)
        stdio.write(`{string.format("%.0f", result.seconds)} virtual seconds, {result.steps} steps\n`)
        for _, violation in report.violations do
            stdio.write(`  {violation.id}: {violation.rule}; {violation.detail}\n`)
        end
        stdio.write(`  violations: {#report.violations}\n`)
        stdio.write(
            `  transfers {report.transfers}, reported done {report.delivered}, `
                .. `on their way at rest {report.inTransit}, parked {report.parked}, records {report.records}\n`
        )
        process.exit(if #report.violations > 0 then 1 else 0)
    end
elseif command == "sweep" then
    local seeds = tonumber(options.seeds or "20") or 20
    local summaries = {}
    local breached = false
    for _, scenario in transferScenarios do
        if options.scenario == nil or options.scenario == scenario.name then
            local started = os.clock()
            local summary = sweepTransfers(scenario, 1, seeds)
            table.insert(summaries, summary)
            breached = breached or next(summary.violations) ~= nil
            stdio.write(
                `{scenario.name}: {seeds} seeds in {string.format("%.1f", os.clock() - started)} s, `
                    .. `{string.format("%.0f", summary.virtualSeconds)} virtual seconds\n`
            )
        end
    end
    local text = `Seeds 1 to {seeds} of each scenario.\n\n{formatTransferSweep(summaries, HOST)}`
    local path = `{OUT}/sweep-transfers.md`
    fs.writeDir(OUT)
    fs.writeFile(path, text)
    stdio.write(`\n{text}\nwritten to {path}\n`)
    process.exit(if breached then 1 else 0)
else
    fail("usage: lune run transfers -- list | replay <scenario> <seed> | sweep [--seeds <count>] [--scenario <name>]")
end
