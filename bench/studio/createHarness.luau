-- What the runner reaches on the playtest server through `eval_server_runtime`: it creates the
-- game of a run, starts the phases of the scenarios each in a thread of its own, and keeps their
-- verdicts until the runner reads them. A phase that throws fails with its stack.
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local createTestGame = require("./createTestGame")
local encodeVerdict = require("./encodeVerdict")
local measureVisits = require("./measureVisits")
local safeRun = require("../../src/libraries/safeRun")

local function createHarness(engine: StudioTypes.Engine, scenarios: { StudioTypes.Scenario }): StudioTypes.Harness
    local game: StudioTypes.TestGame? = nil
    local runId = ""
    local configuredAt = 0
    local memos: { [string]: StudioTypes.Memo } = {}
    local verdicts: { [string]: StudioTypes.Verdict } = {}
    local running: { [string]: boolean } = {}

    local function find(name: string): StudioTypes.Scenario?
        for _, scenario in scenarios do
            if scenario.name == name then
                return scenario
            end
        end
        return nil
    end

    local function configure(givenRunId: string, sink: string?): string
        if sink ~= nil then
            engine.setSink(sink)
        end
        local current = game
        if current ~= nil then
            return current.storage
        end
        runId = givenRunId
        local created = createTestGame(engine, runId)
        game = created
        configuredAt = created.startedAt
        engine.report(`{StudioFormat.LOG_PREFIX} {runId} configured, storage {created.storage}`)
        return created.storage
    end

    local function start(name: string, phaseName: string): string
        local path = `{name}/{phaseName}`
        local scenario = find(name)
        local phase = if scenario ~= nil then scenario.phases[phaseName] else nil
        local current = game
        if phase == nil then
            verdicts[path] = { ok = false, detail = `no phase {path}`, facts = {} }
            return "unknown"
        elseif current == nil then
            verdicts[path] = { ok = false, detail = "the harness was not configured", facts = {} }
            return "unconfigured"
        elseif running[path] then
            return "running"
        end
        local memo = memos[name]
        if memo == nil then
            memo = { ids = {}, expected = {}, since = configuredAt, notes = {} }
            memos[name] = memo
        end
        local stage: StudioTypes.Stage = { engine = engine, game = current, runId = runId, memo = memo }
        verdicts[path] = nil
        running[path] = true
        current.services.tasks.spawn(function()
            local verdict: StudioTypes.Verdict = { ok = false, detail = "the phase did not end", facts = {} }
            local failure = safeRun(function()
                verdict = phase(stage)
            end)
            if failure ~= nil then
                verdict = { ok = false, detail = failure.traceback, facts = {} }
            end
            -- What every phase measures besides its own facts: load and release times, and the
            -- data store budgets left (requirements, section 0).
            for fact, value in measureVisits(current.events) do
                if verdict.facts[fact] == nil then
                    verdict.facts[fact] = value
                end
            end
            for kind, budget in engine.budgets() do
                verdict.facts[`budget{kind}`] = budget
            end
            verdicts[path] = verdict
            running[path] = nil
            engine.report(
                `{StudioFormat.LOG_PREFIX} {runId} {name} {phaseName} {encodeVerdict(current.services, verdict)}`
            )
        end)
        return "started"
    end

    local function finished(name: string, phaseName: string): boolean
        return verdicts[`{name}/{phaseName}`] ~= nil
    end

    local function result(name: string, phaseName: string): string?
        local verdict = verdicts[`{name}/{phaseName}`]
        local current = game
        if verdict == nil or current == nil then
            return nil
        end
        return encodeVerdict(current.services, verdict)
    end

    return { configure = configure, start = start, finished = finished, result = result }
end

return createHarness
