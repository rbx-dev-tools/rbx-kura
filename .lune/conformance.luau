-- The data store conformance suite on the real Roblox service, through Open Cloud. Run it from the
-- repository root:
--
--   lune run conformance                              build, save, run, report, delete the stores
--   lune run conformance -- cleanup [--run-id <id>]   only delete the stores of a run
--   lune run conformance -- simulate                  the same report from the simulated engine:
--                                                     no key, nothing sent to Roblox
--
-- The key and the test place come from ROBLOX_CI_API_KEY, ROBLOX_CI_UNIVERSE_ID and
-- ROBLOX_CI_PLACE_ID. They are never printed and never written: everything this script prints or
-- writes goes through `redact`. The report lands in `bench-out/conformance/`. Exits with 1 when a
-- case fails or diverges from the fake, when the task did not end, or when a store was left
-- behind, and with 2 when it could not start. See docs/bench.md.
local CloudFormat = require("../bench/cloud/CloudFormat")
local CloudTypes = require("../bench/cloud/CloudTypes")
local RealFormat = require("../bench/conformance/real/RealFormat")
local RealTypes = require("../bench/conformance/real/RealTypes")
local buildReport = require("../bench/cloud/buildReport")
local conformanceCases = require("../bench/conformance/conformanceCases")
local createRunId = require("../bench/cloud/createRunId")
local deleteStores = require("../bench/cloud/deleteStores")
local formatReport = require("../bench/cloud/formatReport")
local fs = require("@lune/fs")
local liveTransport = require("../bench/cloud/liveTransport")
local net = require("@lune/net")
local parseOutputLines = require("../bench/cloud/parseOutputLines")
local process = require("@lune/process")
local publishPlace = require("../bench/cloud/publishPlace")
local readCredentials = require("../bench/cloud/readCredentials")
local redact = require("../bench/cloud/redact")
local runFakeCases = require("../bench/cloud/runFakeCases")
local runTask = require("../bench/cloud/runTask")
local serde = require("@lune/serde")
local simulateTask = require("../bench/cloud/simulateTask")
local stdio = require("@lune/stdio")
local storeName = require("../bench/conformance/real/storeName")
local task = require("@lune/task")
local taskScript = require("../bench/cloud/taskScript")
local writeOutside = require("../bench/cloud/writeOutside")

local env: { [string]: string? } = {}
for _, name in { CloudFormat.ENV_KEY, CloudFormat.ENV_UNIVERSE, CloudFormat.ENV_PLACE } do
    env[name] = process.env[name]
end
for _, name in { "GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_STEP_SUMMARY" } do
    env[name] = process.env[name]
end

local secrets: { string } = {}
local function say(text: string)
    stdio.write(redact(text, secrets) .. "\n")
end

local command: string? = nil
local givenRunId: string? = nil
local index = 1
while index <= #process.args do
    local argument = process.args[index]
    if argument == "--run-id" then
        givenRunId = process.args[index + 1]
        index += 1
    elseif argument ~= "--" then
        command = argument
    end
    index += 1
end

math.randomseed(os.time())
local runId = givenRunId
    or createRunId(env, function(): string
        return string.format("%04x%04x", math.random(0, 0xFFFF), math.floor(os.clock() * 1e6) % 0x10000)
    end)
local options: RealTypes.Options = { runId = runId, hourWindowSeconds = CloudFormat.HOUR_WINDOW_SECONDS }
local names: { string } = {}
for _, case in conformanceCases do
    table.insert(names, case.name)
end

-- Prints the report, writes it as JSON and Markdown, and adds it to the job summary on GitHub.
local function publish(report: CloudTypes.Report): number
    local markdown = redact(formatReport(report), secrets)
    fs.writeDir(CloudFormat.OUT)
    fs.writeFile(`{CloudFormat.OUT}/results.md`, markdown)
    fs.writeFile(`{CloudFormat.OUT}/results.json`, redact(serde.encode("json", report, true), secrets))
    local summary = env.GITHUB_STEP_SUMMARY
    if summary ~= nil and summary ~= "" then
        fs.writeFile(summary, (if fs.isFile(summary) then fs.readFile(summary) else "") .. markdown)
    end
    say(markdown)
    say(`written to {CloudFormat.OUT}/results.md and results.json`)
    return if report.ok then 0 else 1
end

if command == "simulate" then
    local started = os.clock()
    local lines, outside = simulateTask(options, true)
    local run: CloudTypes.TaskRun = { state = "COMPLETE", error = nil, lines = lines, seconds = os.clock() - started }
    local report = buildReport(
        runId,
        names,
        run,
        parseOutputLines(lines),
        runFakeCases(),
        outside,
        { deleted = {}, failed = {} },
        true
    )
    process.exit(publish(report))
end

local credentials, missing = readCredentials(env)
if credentials == nil then
    say(`cannot reach Roblox: set {table.concat(missing, ", ")} (see docs/bench.md)`)
    process.exit(2)
end
assert(credentials, "exited above")
secrets = { credentials.key, credentials.universeId, credentials.placeId }
local transport = liveTransport()

local function cleanUp(): CloudTypes.Cleanup
    local ok, cleanup = pcall(function(): CloudTypes.Cleanup
        return deleteStores(transport, credentials, runId, function(text: string): string
            return net.urlEncode(text)
        end)
    end)
    if not ok then
        say("deleting the stores raised an error")
        return {
            deleted = {},
            failed = { storeName(runId, RealFormat.PURPOSE_CASES), storeName(runId, RealFormat.PURPOSE_PROBES) },
        }
    end
    say(`stores of run {runId}: {#cleanup.deleted} deleted, {#cleanup.failed} left behind`)
    return cleanup
end

if command == "cleanup" then
    process.exit(if #cleanUp().failed == 0 then 0 else 1)
elseif command ~= nil then
    say("usage: lune run conformance [-- cleanup [--run-id <id>] | simulate]")
    process.exit(2)
end

-- The run itself. Whatever happens in it, the stores are deleted afterwards.
local outside: CloudTypes.OutsideStats = { sent = 0, failed = 0 }
local run: CloudTypes.TaskRun = { state = "NOT_STARTED", error = nil, lines = {}, seconds = 0 }
local over, writing = false, false

local function writeFromOutside()
    local probes = storeName(runId, RealFormat.PURPOSE_PROBES)
    for round = 1, CloudFormat.OUTSIDE_ROUNDS do
        if over then
            break
        end
        for _, key in { RealFormat.OUTSIDE_CACHE_KEY, RealFormat.OUTSIDE_CONTENDED_KEY } do
            -- A write that raised failed: were it to end this thread, `writing` would stay true
            -- and the run would wait for it for ever, its stores never deleted.
            local called, ok = pcall(writeOutside, transport, credentials, probes, key, round)
            outside.sent += 1
            outside.failed += if called and ok then 0 else 1
        end
        task.wait(CloudFormat.OUTSIDE_ROUND_SECONDS)
    end
    writing = false
end

local ok, problem = pcall(function()
    say(`run {runId}: building the place`)
    local place = `{CloudFormat.OUT}/conformance.rbxl`
    fs.writeDir(CloudFormat.OUT)
    local built = process.exec("rojo", { "build", CloudFormat.PROJECT, "--output", place })
    if not built.ok then
        error(`rojo build failed: {built.stderr}`, 0)
    end

    local version, refusal = publishPlace(transport, credentials, fs.readFile(place))
    if version == nil then
        error(refusal or "saving the place failed", 0)
    end
    say(`saved the place as version {version}, not published; starting the task`)

    local started = false
    local script = taskScript(fs.readFile(CloudFormat.TASK_SOURCE), options)
    run = runTask(transport, credentials, version, script, function(state: string)
        if state == "PROCESSING" and not started then
            started, writing = true, true
            say("the task is running")
            task.spawn(writeFromOutside)
        end
    end)
end)
over = true
if not ok then
    run.error = tostring(problem)
end
-- A write still on its way would land in a store that was just deleted, and bring it back.
while writing do
    task.wait(0.2)
end

local cleanup = cleanUp()
local report = buildReport(runId, names, run, parseOutputLines(run.lines), runFakeCases(), outside, cleanup, false)
process.exit(publish(report))
