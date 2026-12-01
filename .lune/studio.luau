-- The library in a real Roblox Studio playtest with several clients (docs/studio.md). Studio is
-- driven by the tools of the Studio MCP server, which only an agent can call: this script builds
-- the place, prints the exact calls to make, and keeps what the servers send back. Run it from the
-- repository root:
--
--   lune run studio -- build                      build the place into bench-out/studio/studio.rbxl
--   lune run studio -- plan <scenario|all> [--run-id <id>]
--                                                 the calls that run the scenarios, in order, as
--                                                 JSON lines: setup, each scenario, cleanup
--   lune run studio -- sink                       listen for what a closing server sends, and append
--                                                 it to bench-out/studio/sink.log (keep it running)
--   lune run studio -- verdict <run> <scenario> <phase>
--                                                 the verdict a server sent to the sink, waited for
--                                                 up to 45 s: exits with 0
--                                                 when it passed, 1 when it failed or is missing
--
-- The setup call sets the universe and the place of the experience the run uses, from
-- ROBLOX_CI_UNIVERSE_ID and ROBLOX_CI_PLACE_ID. They are printed in that one call, for the agent to
-- send, and never written to a file.
local CloudFormat = require("../bench/cloud/CloudFormat")
local StudioFormat = require("../bench/studio/StudioFormat")
local StudioTypes = require("../bench/studio/StudioTypes")
local findVerdictLine = require("../bench/studio/findVerdictLine")
local fs = require("@lune/fs")
local net = require("@lune/net")
local planScenario = require("../bench/studio/planScenario")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local studioScenarios = require("../bench/studio/studioScenarios")
local task = require("@lune/task")

local OUT = "bench-out/studio"
local SINK_LOG = `{OUT}/sink.log`

local arguments: { string } = {}
local runId: string? = nil
local index = 1
while index <= #process.args do
    local argument = process.args[index]
    if argument == "--run-id" then
        runId = process.args[index + 1]
        index += 1
    elseif argument ~= "--" then
        table.insert(arguments, argument)
    end
    index += 1
end

local function fail(message: string, code: number): never
    stdio.ewrite(message .. "\n")
    return process.exit(code)
end

local function emit(call: StudioTypes.Call)
    stdio.write(serde.encode("json", call) .. "\n")
end

local command = arguments[1]
if command == "build" then
    fs.writeDir(OUT)
    local rojo = process.env.ROJO or "rojo"
    local result = process.exec(rojo, { "build", "studio.project.json", "-o", `{OUT}/studio.rbxl` })
    stdio.write(result.stdout)
    stdio.ewrite(result.stderr)
    process.exit(if result.ok then 0 else 1)
elseif command == "plan" then
    local wanted = arguments[2] or "all"
    math.randomseed(os.time())
    local run = runId or string.format("s%04x%04x", math.random(0, 0xFFFF), math.floor(os.clock() * 1e6) % 0x10000)
    if string.match(run, "^[%w]+$") == nil or #run > StudioFormat.MAX_RUN_ID_LENGTH then
        fail(`the run id "{run}" must be letters and digits, {StudioFormat.MAX_RUN_ID_LENGTH} at most`, 2)
    end
    local universe, place = process.env[CloudFormat.ENV_UNIVERSE], process.env[CloudFormat.ENV_PLACE]
    if
        universe == nil
        or place == nil
        or string.match(universe, "^%d+$") == nil
        or string.match(place, "^%d+$") == nil
    then
        fail(`{CloudFormat.ENV_UNIVERSE} and {CloudFormat.ENV_PLACE} must hold the ids of the test experience`, 2)
    end
    emit({
        tool = "execute_luau",
        arguments = { code = `game:SetUniverseId({universe})\ngame:SetPlaceId({place})\nreturn game.GameId` },
        note = `setup of run {run}: open bench-out/studio/studio.rbxl in Studio first, and start the sink`,
    })
    local matched = 0
    for _, scenario in studioScenarios do
        if wanted == "all" or wanted == scenario.name then
            matched += 1
            emit({ tool = "scenario", arguments = { name = scenario.name }, note = scenario.proves })
            for _, call in planScenario(scenario, run) do
                emit(call)
            end
        end
    end
    if matched == 0 then
        fail(`no scenario named "{wanted}"`, 2)
    end
    emit({
        tool = "execute_luau",
        arguments = { code = `return require({StudioFormat.EDIT_PATH}).cleanup("{run}")` },
        note = "delete what the run wrote to the data stores",
    })
    process.exit(0)
elseif command == "sink" then
    fs.writeDir(OUT)
    net.serve(StudioFormat.SINK_PORT, {
        address = "http://127.0.0.1",
        handleRequest = function(request: net.ServeRequest): net.ServeResponse
            local previous = if fs.isFile(SINK_LOG) then fs.readFile(SINK_LOG) else ""
            fs.writeFile(SINK_LOG, previous .. request.body .. "\n")
            stdio.write(request.body .. "\n")
            return { status = 200, body = "ok" }
        end,
    })
    stdio.write(`sink listening on 127.0.0.1:{StudioFormat.SINK_PORT}, writing {SINK_LOG}\n`)
elseif command == "verdict" then
    local run, scenario, phase = arguments[2], arguments[3], arguments[4]
    if run == nil or scenario == nil or phase == nil then
        fail("usage: lune run studio -- verdict <run> <scenario> <phase>", 2)
    else
        -- A Studio stop answers before the server has run its BindToClose callbacks: the
        -- verdict can come up to the 30 seconds of the close later.
        local line: string? = nil
        local deadline = os.clock() + StudioFormat.SINK_WAIT_SECONDS
        repeat
            local log = if fs.isFile(SINK_LOG) then fs.readFile(SINK_LOG) else ""
            line = findVerdictLine(log, run, scenario, phase)
            if line == nil then
                task.wait(1)
            end
        until line ~= nil or os.clock() > deadline
        if line == nil then
            fail(`no verdict of {scenario} {phase} for run {run} in {SINK_LOG}`, 1)
        else
            stdio.write(line .. "\n")
            local verdict = serde.decode("json", line)
            process.exit(if type(verdict) == "table" and verdict.ok == true then 0 else 1)
        end
    end
else
    fail(
        "usage: lune run studio -- build | plan <scenario|all> [--run-id <id>] | sink | verdict <run> <scenario> <phase>",
        2
    )
end
