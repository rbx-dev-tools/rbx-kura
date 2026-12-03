-- The core of the library on real Roblox servers, through Open Cloud. Run it from the repository
-- root:
--
--   lune run realcore                              build, save, run the tasks, judge, delete the stores
--   lune run realcore -- cleanup [--run-id <id>]   only delete the stores of a run
--   lune run realcore -- simulate [--seed <n>]     the same report from simulated servers:
--                                                  no key, nothing sent to Roblox
--
-- Luau execution tasks run on the same saved version of the test place, each a real server of one
-- universe playing one role of the scenarios of `bench/realcore`, with nothing between them but the
-- data stores and their clocks. They start in waves (`planWaves`), since Open Cloud runs only so
-- many at once. The key and the test place come from
-- ROBLOX_CI_API_KEY, ROBLOX_CI_UNIVERSE_ID and ROBLOX_CI_PLACE_ID. They are never printed and never
-- written: everything this script prints or writes goes through `redact`. The report lands in
-- `bench-out/realcore/`. Exits with 1 when a scenario fails, when the library reported a defect,
-- when a task did not end or when a store was left behind, and with 2 when it could not start.
-- See docs/bench.md.
local CloudFormat = require("../bench/cloud/CloudFormat")
local CloudTypes = require("../bench/cloud/CloudTypes")
local CoreRunFormat = require("../bench/realcore/CoreRunFormat")
local buildCoreReport = require("../bench/cloud/buildCoreReport")
local coreStoreNames = require("../bench/cloud/coreStoreNames")
local coreTaskScript = require("../bench/cloud/coreTaskScript")
local createRunId = require("../bench/cloud/createRunId")
local deleteCoreStores = require("../bench/cloud/deleteCoreStores")
local formatCoreReport = require("../bench/cloud/formatCoreReport")
local fs = require("@lune/fs")
local liveTransport = require("../bench/cloud/liveTransport")
local net = require("@lune/net")
local parseEvents = require("../bench/realcore/parseEvents")
local planWaves = require("../bench/cloud/planWaves")
local process = require("@lune/process")
local publishPlace = require("../bench/cloud/publishPlace")
local readCredentials = require("../bench/cloud/readCredentials")
local redact = require("../bench/cloud/redact")
local runTask = require("../bench/cloud/runTask")
local safeRun = require("../src/libraries/safeRun")
local serde = require("@lune/serde")
local simulateCoreTasks = require("../bench/cloud/simulateCoreTasks")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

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
local seed = 1
local index = 1
while index <= #process.args do
    local argument = process.args[index]
    if argument == "--run-id" then
        givenRunId = process.args[index + 1]
        index += 1
    elseif argument == "--seed" then
        seed = tonumber(process.args[index + 1]) or seed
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

local function encodeJson(value: unknown): string
    return serde.encode("json", value)
end

local function decodeJson(json: string): unknown
    return serde.decode("json", json)
end

-- Judges the lines of the tasks, prints the report, writes it as JSON and Markdown with the
-- events it was made from, and adds it to the job summary on GitHub.
local function publish(
    tasks: { CloudTypes.CoreTask },
    lines: { string },
    cleanup: CloudTypes.Cleanup,
    simulated: boolean
): number
    local events, unreadable = parseEvents(lines, decodeJson)
    local report = buildCoreReport(runId, tasks, events, unreadable, cleanup, simulated)
    local markdown = redact(formatCoreReport(report), secrets)
    local written: { string } = {}
    for _, event in events do
        table.insert(written, encodeJson(event))
    end
    fs.writeDir(CloudFormat.CORE_OUT)
    fs.writeFile(`{CloudFormat.CORE_OUT}/results.md`, markdown)
    fs.writeFile(`{CloudFormat.CORE_OUT}/results.json`, redact(serde.encode("json", report, true), secrets))
    fs.writeFile(`{CloudFormat.CORE_OUT}/events.jsonl`, redact(table.concat(written, "\n"), secrets) .. "\n")
    local summary = env.GITHUB_STEP_SUMMARY
    if summary ~= nil and summary ~= "" then
        fs.writeFile(summary, (if fs.isFile(summary) then fs.readFile(summary) else "") .. markdown)
    end
    say(markdown)
    say(`written to {CloudFormat.CORE_OUT}/results.md, results.json and events.jsonl`)
    return if report.ok then 0 else 1
end

if command == "simulate" then
    local started = os.clock()
    local printed = simulateCoreTasks(seed, runId, CoreRunFormat.TASK_ROLES, encodeJson)
    local tasks: { CloudTypes.CoreTask } = {}
    local lines: { string } = {}
    for _, role in CoreRunFormat.TASK_ROLES do
        table.insert(tasks, { role = role, state = "COMPLETE", error = nil, seconds = os.clock() - started })
        table.move(printed[role], 1, #printed[role], #lines + 1, lines)
    end
    process.exit(publish(tasks, lines, { deleted = {}, failed = {} }, true))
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
    local ok, cleanup = pcall(deleteCoreStores, transport, credentials, runId, function(text: string): string
        return net.urlEncode(text)
    end)
    if not ok then
        say("deleting the stores raised an error")
        return { deleted = {}, failed = coreStoreNames(runId) }
    end
    say(`stores of run {runId}: {#cleanup.deleted} deleted, {#cleanup.failed} left behind`)
    return cleanup
end

if command == "cleanup" then
    process.exit(if #cleanUp().failed == 0 then 0 else 1)
elseif command ~= nil then
    say("usage: lune run realcore [-- cleanup [--run-id <id>] | simulate [--seed <n>]]")
    process.exit(2)
end

-- The run itself. Whatever happens in it, the stores are deleted afterwards.
local tasks: { CloudTypes.CoreTask } = {}
local lines: { string } = {}
local ok, problem = pcall(function()
    say(`run {runId}: building the place`)
    local place = `{CloudFormat.CORE_OUT}/realcore.rbxl`
    fs.writeDir(CloudFormat.CORE_OUT)
    local built = process.exec("rojo", { "build", CloudFormat.PROJECT, "--output", place })
    if not built.ok then
        error(`rojo build failed: {built.stderr}`, 0)
    end

    local version, refusal = publishPlace(transport, credentials, fs.readFile(place))
    if version == nil then
        error(refusal or "saving the place failed", 0)
    end
    say(`saved the place as version {version}, not published; {#CoreRunFormat.TASK_ROLES} tasks to run`)

    local source = fs.readFile(CloudFormat.CORE_TASK_SOURCE)
    local ended = 0
    local function startRole(role: string)
        task.spawn(function()
            -- Counted as ended whatever happens: a role that raised would otherwise leave the
            -- loop below waiting for ever, and the stores of the run never deleted.
            local roleFailure = safeRun(function()
                local announced = false
                local script = coreTaskScript(source, { runId = runId, role = role })
                local run = runTask(transport, credentials, version, script, function(state: string)
                    if state == "PROCESSING" and not announced then
                        announced = true
                        say(`task {role} is running`)
                    end
                end)
                table.insert(tasks, { role = role, state = run.state, error = run.error, seconds = run.seconds })
                table.move(run.lines, 1, #run.lines, #lines + 1, lines)
            end)
            if roleFailure ~= nil then
                table.insert(tasks, { role = role, state = "RAISED", error = roleFailure.traceback, seconds = 0 })
            end
            ended += 1
        end)
    end
    -- A wave starts when every task of the one before has ended.
    local startedCount = 0
    for number, wave in planWaves(CoreRunFormat.TASK_ROLES, CoreRunFormat.BARRIER, CloudFormat.TASKS_AT_ONCE) do
        say(`wave {number}: starting tasks {table.concat(wave, ", ")}`)
        for _, role in wave do
            startedCount += 1
            startRole(role)
        end
        while ended < startedCount do
            task.wait(0.5)
        end
    end
    table.sort(tasks, function(a: CloudTypes.CoreTask, b: CloudTypes.CoreTask): boolean
        return a.role < b.role
    end)
end)
if not ok then
    say(`the run stopped: {tostring(problem)}`)
    table.insert(tasks, { role = "-", state = "NOT_STARTED", error = tostring(problem), seconds = 0 })
end

process.exit(publish(tasks, lines, cleanUp(), false))
