-- Runs the seeds of a sweep in worker processes (`lune run bench -- worker`), several at once, and
-- returns every outcome and every failure. Each worker is handed one seed at a time, the next as
-- soon as it answers, so a slow scenario does not hold the others back. The outcomes come back in
-- the order they end; `summariseSeeds` puts them back in the order of the seeds.
--
-- Nothing is dropped, nor counted twice: every seed ends once, with an outcome or a `RunFailure`,
-- and the next seed goes to a fresh worker after a failure. A worker guards each of its runs itself
-- (time and heap, `runScenario`). When that guard could not act, a thread that never yields, the
-- sweep fails the seed after `killAfter` seconds, kills the worker and starts a fresh one at once:
-- it never waits for the output of a killed worker to end, which a launcher in front of Lune (a
-- rokit shim) may keep open, and the reader still blocked on that output is left behind, ignored.
local SweepFormat = require("./SweepFormat")
local SweepTypes = require("./SweepTypes")
local abandonWorker = require("./abandonWorker")
local buryWorker = require("./buryWorker")
local decodeAnswer = require("./decodeAnswer")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")
local readAnswer = require("./readAnswer")
local startWorker = require("./startWorker")
local task = require("@lune/task")

type Unit = SweepTypes.Unit
type Worker = SweepTypes.Worker
type Slot = SweepTypes.Slot
type RunFailure = SweepTypes.RunFailure

local function sweepInParallel(units: { Unit }, plan: SweepTypes.Plan): ({ SweepTypes.SeedOutcome }, { RunFailure })
    -- Sets where a slot stands. A function, so the type of the state checks the table given.
    local function moveTo(slot: Slot, state: SweepTypes.SlotState)
        slot.state = state
    end

    local outcomes: { SweepTypes.SeedOutcome } = {}
    local failures: { RunFailure } = {}
    local settled: { [Unit]: boolean } = {}
    local endedProblem: string? = nil
    local nextUnit = 1
    local workers = math.max(1, math.min(plan.jobs, #units))
    local finished = 0
    local slots: { Slot } = {}

    -- Records how a seed ended, once whatever happens after, and tells the plan.
    local function settle(unit: Unit, answer: SweepTypes.WorkerAnswer)
        if settled[unit] then
            return
        end
        settled[unit] = true
        local outcome: SweepTypes.SeedOutcome? = nil
        if answer.kind == "outcome" then
            outcome = answer.outcome
            table.insert(outcomes, answer.outcome)
        elseif answer.kind == "failed" then
            table.insert(failures, answer.failure)
        else
            exhaustiveMatch(answer.kind)
        end
        xpcall(plan.ended, function(problem: unknown)
            endedProblem = endedProblem or tostring(problem)
        end, unit, outcome)
    end

    local function fail(unit: Unit, failure: RunFailure)
        settle(unit, { kind = "failed", failure = failure })
    end

    local listen: (slot: Slot, worker: Worker) -> ()

    -- Gives the slot its next seed, starting a worker if it has none, or closes it when no seed is
    -- left. A seed whose worker cannot be started or spoken to fails, and the next one is tried.
    local function dispatch(slot: Slot)
        while true do
            local state = slot.state
            if nextUnit > #units then
                moveTo(slot, { kind = "done" })
                finished += 1
                if state.kind == "ready" then
                    local closing = state.worker
                    pcall(function()
                        closing.child.stdin:close()
                    end)
                    if buryWorker(closing) == nil then
                        abandonWorker(closing)
                    end
                end
                return
            end
            local unit = units[nextUnit]
            nextUnit += 1
            local running: Worker
            if state.kind == "ready" then
                running = state.worker
            else
                local ok, started = pcall(startWorker, plan.program, plan.arguments)
                if not ok then
                    moveTo(slot, { kind = "idle" })
                    fail(unit, {
                        kind = "cannotStart",
                        scenario = unit.scenario,
                        seed = unit.seed,
                        program = plan.program,
                        problem = tostring(started),
                    })
                    continue
                end
                running = started
                task.spawn(listen, slot, started)
            end
            moveTo(slot, { kind = "running", worker = running, unit = unit, since = os.clock() })
            local problem: string? = nil
            xpcall(function()
                running.child.stdin:write(`{unit.scenario} {unit.seed}\n`)
            end, function(caught: unknown)
                problem = tostring(caught)
            end)
            if problem == nil then
                return
            end
            moveTo(slot, { kind = "idle" })
            abandonWorker(running)
            fail(unit, { kind = "lostWorker", scenario = unit.scenario, seed = unit.seed, problem = problem })
        end
    end

    -- `dispatch`; a slot that breaks in the sweep's own hands is closed, and its seed failed.
    local function advance(slot: Slot)
        local problem: string? = nil
        xpcall(dispatch, function(caught: unknown)
            problem = tostring(caught)
        end, slot)
        if problem == nil then
            return
        end
        local state = slot.state
        if state.kind == "running" then
            abandonWorker(state.worker)
            local unit = state.unit
            fail(unit, { kind = "lostWorker", scenario = unit.scenario, seed = unit.seed, problem = problem })
        elseif state.kind == "ready" then
            abandonWorker(state.worker)
        end
        if state.kind ~= "done" then
            moveTo(slot, { kind = "done" })
            finished += 1
        end
    end

    -- Ends the seed a worker held with a failure, kills the worker and moves the slot on.
    local function drop(slot: Slot, worker: Worker, unit: Unit, failure: RunFailure)
        moveTo(slot, { kind = "idle" })
        abandonWorker(worker)
        fail(unit, failure)
        advance(slot)
    end

    -- Reads the answers of one worker for as long as it holds its slot. Once the slot has moved on
    -- (its worker was killed, or closed), whatever the read returns is ignored.
    function listen(slot: Slot, worker: Worker)
        while true do
            local read, line = pcall(readAnswer, worker)
            local state = slot.state
            if state.kind ~= "running" or state.worker ~= worker then
                return
            end
            local unit, scenario, seed = state.unit, state.unit.scenario, state.unit.seed
            if not read then
                return drop(
                    slot,
                    worker,
                    unit,
                    { kind = "lostWorker", scenario = scenario, seed = seed, problem = tostring(line) }
                )
            elseif line == nil then
                moveTo(slot, { kind = "idle" })
                local code = buryWorker(worker)
                fail(unit, { kind = "died", scenario = scenario, seed = seed, code = code, errors = worker.errors })
                return advance(slot)
            end
            local decoded, answer = pcall(decodeAnswer, line)
            if not decoded then
                return drop(slot, worker, unit, {
                    kind = "unreadable",
                    scenario = scenario,
                    seed = seed,
                    line = string.sub(line, 1, 200),
                    problem = tostring(answer),
                })
            end
            local answeredScenario, answeredSeed = "", -1
            if answer.kind == "outcome" then
                answeredScenario, answeredSeed = answer.outcome.scenario, answer.outcome.seed
            elseif answer.kind == "failed" then
                answeredScenario, answeredSeed = answer.failure.scenario, answer.failure.seed
            else
                exhaustiveMatch(answer.kind)
            end
            if answeredScenario ~= scenario or answeredSeed ~= seed then
                return drop(slot, worker, unit, {
                    kind = "wrongRun",
                    scenario = scenario,
                    seed = seed,
                    answeredScenario = answeredScenario,
                    answeredSeed = answeredSeed,
                })
            end
            if answer.kind == "failed" then
                -- A worker ends after a failure: the next seed goes to a fresh one.
                moveTo(slot, { kind = "idle" })
                if buryWorker(worker) == nil then
                    abandonWorker(worker)
                end
                settle(unit, answer)
                return advance(slot)
            end
            moveTo(slot, { kind = "ready", worker = worker })
            settle(unit, answer)
            -- The worker keeps its slot with its next seed, or the slot closes and the next read
            -- ends.
            advance(slot)
        end
    end

    for _ = 1, workers do
        local slot: Slot = { state = { kind = "idle" } }
        table.insert(slots, slot)
        task.spawn(advance, slot)
    end
    while finished < workers do
        task.wait(SweepFormat.MONITOR_SECONDS)
        for _, slot in slots do
            local state = slot.state
            if state.kind == "running" and os.clock() - state.since > plan.killAfter then
                local unit = state.unit
                local elapsed = os.clock() - state.since
                moveTo(slot, { kind = "idle" })
                abandonWorker(state.worker)
                fail(unit, { kind = "killed", scenario = unit.scenario, seed = unit.seed, afterSeconds = elapsed })
                task.spawn(advance, slot)
            end
        end
    end
    -- Seeds no slot took, when every slot broke down: failed too, never silently left out.
    for _, unit in units do
        if not settled[unit] then
            fail(unit, { kind = "neverRun", scenario = unit.scenario, seed = unit.seed })
        end
    end
    if endedProblem ~= nil then
        error(`the progress callback of the sweep failed: {endedProblem}`, 0)
    end
    return outcomes, failures
end

return sweepInParallel
