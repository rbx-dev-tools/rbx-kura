-- The immutability study (docs/immutability.md), in Lune and on real Roblox servers. Run it from
-- the repository root:
--
--   lune run immutability                  the pass in Lune (21 rounds), a minute or two
--   lune run immutability -- quick         the same with 3 rounds, to see that it runs
--   lune run immutability -- simulate      what the engine tasks run, in Lune: no key, nothing sent
--   lune run immutability -- place         build the place of the engine run, without saving it
--   lune run immutability -- cloud         build and save the place, run the tasks, write the results
--   lune run immutability -- report <dir>  turn downloaded results into the tables of the document
--
-- The pass in Lune writes `bench-out/immutability/lune/`, a run on the engine (or its simulation)
-- `bench-out/immutability/cloud/`, each a `results.json` and a `results.md`. The cloud run reads the
-- key and the test place from ROBLOX_CI_API_KEY, ROBLOX_CI_UNIVERSE_ID and ROBLOX_CI_PLACE_ID, never
-- prints them, and touches no data store. It exits with 1 when a task did not end with every
-- measure taken, and with 2 when it could not start.
local CloudFormat = require("../bench/cloud/CloudFormat")
local ImmutFormat = require("../bench/immutability/ImmutFormat")
local ImmutTypes = require("../bench/immutability/ImmutTypes")
local addRecord = require("../bench/immutability/report/addRecord")
local collectSources = require("../bench/cloud/collectSources")
local createResults = require("../bench/immutability/report/createResults")
local fillSection = require("../bench/immutability/report/fillSection")
local formatResults = require("../bench/immutability/report/formatResults")
local fs = require("@lune/fs")
local immutPlaceFiles = require("../bench/cloud/immutPlaceFiles")
local immutTaskScript = require("../bench/cloud/immutTaskScript")
local liveTransport = require("../bench/cloud/liveTransport")
local parseStudyLines = require("../bench/immutability/report/parseStudyLines")
local process = require("@lune/process")
local publishPlace = require("../bench/cloud/publishPlace")
local readCredentials = require("../bench/cloud/readCredentials")
local readResultsFile = require("../bench/immutability/report/readResultsFile")
local redact = require("../bench/cloud/redact")
local runStudy = require("../bench/immutability/measure/runStudy")
local runTask = require("../bench/cloud/runTask")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local variantModules = {
    buildPlan = require("../bench/immutability/measure/buildPlan"),
    timeRound = require("../bench/immutability/measure/timeRound"),
    spin = require("../bench/immutability/measure/spinProbe"),
    observeSemantics = require("../bench/immutability/semantics/observeSemantics"),
}

local secrets: { string } = {}
local function say(text: string)
    stdio.write(redact(text, secrets) .. "\n")
end

local arguments: { string } = {}
for _, argument in process.args do
    if argument ~= "--" then
        table.insert(arguments, argument)
    end
end
local command = arguments[1] or "lune"

local function encodeJson(value: unknown): string
    return serde.encode("json", value)
end

local function decodeJson(json: string): unknown
    return serde.decode("json", json)
end

-- The study's modules as loaded by Lune, under a variant's name. Lune has one way to run them.
local function luneVariant(name: string): ImmutTypes.Variant
    return {
        name = name,
        buildPlan = variantModules.buildPlan,
        timeRound = variantModules.timeRound,
        spin = variantModules.spin,
        observeSemantics = variantModules.observeSemantics,
    }
end

local function resultsOf(file: ImmutTypes.ResultsFile): ImmutTypes.Results
    local results = createResults()
    for _, record in file.records do
        addRecord(results, record)
    end
    return results
end

local function readFile(path: string): ImmutTypes.ResultsFile?
    return if fs.isFile(path) then readResultsFile(fs.readFile(path), decodeJson) else nil
end

-- Writes a results file and its Markdown, and prints the Markdown.
local function publish(folder: string, file: ImmutTypes.ResultsFile, lune: ImmutTypes.ResultsFile?)
    local engine = if file.suite == ImmutFormat.SUITE_ENGINE then file else nil
    local lines = formatResults(
        engine,
        if engine then resultsOf(engine) else nil,
        if lune then resultsOf(lune) elseif engine == nil then resultsOf(file) else nil,
        "##"
    )
    local markdown = redact(table.concat(lines, "\n"), secrets) .. "\n"
    fs.writeDir(folder)
    fs.writeFile(`{folder}/results.json`, redact(serde.encode("json", file, true), secrets))
    fs.writeFile(`{folder}/results.md`, markdown)
    say(markdown)
    say(`written to {folder}/results.json and results.md`)
end

-- Every results file under a folder, by suite: what `gh run download` gave, however it is nested.
local function findResults(folder: string, into: { [string]: ImmutTypes.ResultsFile })
    for _, entry in fs.readDir(folder) do
        local path = `{folder}/{entry}`
        if fs.isDir(path) then
            findResults(path, into)
        elseif entry == "results.json" then
            local file = readFile(path)
            if file ~= nil and into[file.suite] == nil then
                into[file.suite] = file
            end
        end
    end
end

local function placeFile(): string
    local folder = `{ImmutFormat.OUT}/place`
    if fs.isDir(folder) then
        fs.removeDir(folder)
    end
    local files = immutPlaceFiles(collectSources(ImmutFormat.ENGINE_ENTRIES, fs.readFile), fs.readFile)
    for path, content in files do
        local directory = string.match(`{folder}/{path}`, "^(.*)/[^/]*$")
        fs.writeDir(directory or folder)
        fs.writeFile(`{folder}/{path}`, content)
    end
    local place = `{folder}/immutability.rbxl`
    local built = process.exec("rojo", { "build", `{folder}/immutability.project.json`, "--output", place })
    if not built.ok then
        error(`rojo build failed: {built.stderr}`, 0)
    end
    return place
end

local function engineDone(file: ImmutTypes.ResultsFile): boolean
    local results = resultsOf(file)
    local complete = 0
    for _, ending in results.ends do
        complete += if ending.stopped == nil then 1 else 0
    end
    return complete == ImmutFormat.ENGINE_TASKS and results.unreadable == 0
end

if command == "lune" or command == "quick" then
    local started = os.clock()
    local records: { unknown } = {}
    local rounds = if command == "quick" then ImmutFormat.QUICK_ROUNDS else ImmutFormat.ROUNDS
    runStudy({ luneVariant("plain") }, { rounds = rounds, task = 1, deadline = nil, clock = os.clock }, function(record)
        table.insert(records, decodeJson(encodeJson(record))) -- as the report will read it
    end)
    publish(`{ImmutFormat.OUT}/lune`, {
        suite = ImmutFormat.SUITE_LUNE,
        simulated = false,
        tasks = { { state = "COMPLETE", error = nil, seconds = os.clock() - started } },
        records = records,
    })
    process.exit(0)
elseif command == "simulate" then
    -- The tasks' driver with the same modules under both names: the native column measures nothing.
    local lines: { string } = {}
    local tasks: { ImmutTypes.TaskRun } = {}
    for index = 1, ImmutFormat.ENGINE_TASKS do
        local started = os.clock()
        local variants = { luneVariant("plain"), luneVariant("native") }
        local settings: ImmutTypes.Settings = {
            rounds = ImmutFormat.QUICK_ROUNDS,
            task = index,
            deadline = ImmutFormat.TASK_DEADLINE_SECONDS,
            clock = os.clock,
        }
        runStudy(variants, settings, function(record)
            table.insert(lines, ImmutFormat.RECORD_PREFIX .. encodeJson(record))
        end)
        table.insert(tasks, { state = "COMPLETE", error = nil, seconds = os.clock() - started })
    end
    local file: ImmutTypes.ResultsFile = {
        suite = ImmutFormat.SUITE_ENGINE,
        simulated = true,
        tasks = tasks,
        records = parseStudyLines(lines, decodeJson),
    }
    publish(`{ImmutFormat.OUT}/cloud`, file, readFile(`{ImmutFormat.OUT}/lune/results.json`))
    process.exit(if engineDone(file) then 0 else 1)
elseif command == "place" then
    say(`built {placeFile()}, not saved`)
    process.exit(0)
elseif command == "report" then
    local folder = arguments[2]
    if folder == nil or not fs.isDir(folder) then
        say("usage: lune run immutability -- report <folder of the downloaded results>")
        process.exit(2)
    end
    assert(folder, "exited above")
    local found: { [string]: ImmutTypes.ResultsFile } = {}
    findResults(folder, found)
    local engine, lune = found[ImmutFormat.SUITE_ENGINE], found[ImmutFormat.SUITE_LUNE]
    if engine == nil then
        say(`no results of a run on the engine under {folder}`)
        process.exit(2)
    end
    local lines = formatResults(engine, resultsOf(engine), if lune then resultsOf(lune) else nil, "####")
    local body = table.concat(lines, "\n")
    fs.writeDir(ImmutFormat.OUT)
    fs.writeFile(`{ImmutFormat.OUT}/report.md`, body .. "\n")
    local filled = fillSection(fs.readFile(ImmutFormat.DOC), ImmutFormat.DOC_BEGIN, ImmutFormat.DOC_END, body)
    if filled == nil then
        say(`{ImmutFormat.DOC} has lost its markers; the report is in {ImmutFormat.OUT}/report.md`)
        process.exit(1)
    end
    fs.writeFile(ImmutFormat.DOC, filled or "")
    say(body)
    say(`written into {ImmutFormat.DOC} and {ImmutFormat.OUT}/report.md`)
    process.exit(0)
elseif command ~= "cloud" then
    say("usage: lune run immutability [-- quick | simulate | place | cloud | report <folder>]")
    process.exit(2)
end

-- The run on the engine.
local credentials, missing = readCredentials({
    [CloudFormat.ENV_KEY] = process.env[CloudFormat.ENV_KEY],
    [CloudFormat.ENV_UNIVERSE] = process.env[CloudFormat.ENV_UNIVERSE],
    [CloudFormat.ENV_PLACE] = process.env[CloudFormat.ENV_PLACE],
})
if credentials == nil then
    say(`cannot reach Roblox: set {table.concat(missing, ", ")} (see docs/bench.md)`)
    process.exit(2)
end
assert(credentials, "exited above")
secrets = { credentials.key, credentials.universeId, credentials.placeId }
local transport = liveTransport()

local tasks: { ImmutTypes.TaskRun } = {}
local lines: { string } = {}
local ok, problem = pcall(function()
    local place = placeFile()
    local version, refusal = publishPlace(transport, credentials, fs.readFile(place))
    if version == nil then
        error(refusal or "saving the place failed", 0)
    end
    say(`saved the place as version {version}, not published; {ImmutFormat.ENGINE_TASKS} tasks, one at a time`)
    local source = fs.readFile(ImmutFormat.TASK_SOURCE)
    for index = 1, ImmutFormat.ENGINE_TASKS do
        local options = { task = index, rounds = ImmutFormat.ROUNDS, deadline = ImmutFormat.TASK_DEADLINE_SECONDS }
        local announced = false
        local run = runTask(transport, credentials, version, immutTaskScript(source, options), function(state: string)
            if state == "PROCESSING" and not announced then
                announced = true
                say(`task {index} is running`)
            end
        end)
        say(`task {index}: {run.state} in {string.format("%.0f", run.seconds)} s`)
        table.insert(tasks, { state = run.state, error = run.error, seconds = run.seconds })
        table.move(run.lines, 1, #run.lines, #lines + 1, lines)
    end
end)
if not ok then
    say(`the run stopped: {tostring(problem)}`)
    table.insert(tasks, { state = "NOT_STARTED", error = tostring(problem), seconds = 0 })
end

local file: ImmutTypes.ResultsFile = {
    suite = ImmutFormat.SUITE_ENGINE,
    simulated = false,
    tasks = tasks,
    records = parseStudyLines(lines, decodeJson),
}
publish(`{ImmutFormat.OUT}/cloud`, file, readFile(`{ImmutFormat.OUT}/lune/results.json`))
process.exit(if ok and engineDone(file) then 0 else 1)
