-- Runs the seeds of a sweep in worker processes (`lune run bench -- worker`), several at once, and
-- returns every outcome and every failure. Each worker is handed one seed at a time, the next as
-- soon as it answers, so a slow scenario does not hold the others back. The outcomes come back in
-- the order they end; `summariseSeeds` puts them back in the order of the seeds.
--
-- Nothing is dropped: a run the worker reports failed, a worker that dies or answers what cannot
-- be read, and a worker killed because its run overstayed its limit all become a `RunFailure` of
-- their seed, and the next seed goes to a fresh worker. A worker guards each of its runs itself
-- (time and heap, `runScenario`); the sweep kills it only when that guard could not act, a thread
-- that never yields, after `killAfter` seconds.
local SweepFormat = require("./SweepFormat")
local SweepTypes = require("./SweepTypes")
local asTable = require("../fakes/asTable")
local decodeOutcome = require("./decodeOutcome")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

export type Unit = { scenario: string, seed: number }

export type Plan = {
    -- The program and the arguments that start one worker.
    program: string,
    arguments: { string },
    jobs: number,
    -- Real seconds a run may take before the sweep kills its worker.
    killAfter: number,
    -- Told of every run that ended, in the order they end: for progress lines.
    ended: (unit: Unit, outcome: SweepTypes.SeedOutcome?) -> (),
}

type Slot = {
    child: process.ChildProcess?,
    unit: Unit?,
    since: number,
    killed: string?,
    -- The end of what the worker wrote on its error output, for the message of a failure.
    errors: string,
    buffer: string,
}

-- The next line the worker wrote that starts with one of the answer prefixes, or nil once its
-- output has ended.
local function readAnswer(slot: Slot, child: process.ChildProcess): string?
    while true do
        local cut = string.find(slot.buffer, "\n", 1, true)
        if cut ~= nil then
            local line = string.gsub(string.sub(slot.buffer, 1, cut - 1), "\r$", "")
            slot.buffer = string.sub(slot.buffer, cut + 1)
            if
                string.sub(line, 1, #SweepFormat.OUTCOME_PREFIX) == SweepFormat.OUTCOME_PREFIX
                or string.sub(line, 1, #SweepFormat.FAILED_PREFIX) == SweepFormat.FAILED_PREFIX
            then
                return line
            end
        else
            local chunk = child.stdout:read(65536)
            if chunk == nil or chunk == "" then
                return nil
            end
            slot.buffer ..= chunk
        end
    end
end

local function sweepInParallel(units: { Unit }, plan: Plan): ({ SweepTypes.SeedOutcome }, { SweepTypes.RunFailure })
    local outcomes: { SweepTypes.SeedOutcome } = {}
    local failures: { SweepTypes.RunFailure } = {}
    local nextUnit = 1
    local workers = math.max(1, math.min(plan.jobs, #units))
    local finished = 0
    local slots: { Slot } = {}

    local function start(slot: Slot): process.ChildProcess
        local child = process.create(plan.program, plan.arguments)
        slot.child, slot.errors, slot.buffer = child, "", ""
        -- Drained at all times: a worker blocked on a full error pipe would never answer.
        task.spawn(function()
            while true do
                local chunk = child.stderr:read(65536)
                if chunk == nil or chunk == "" then
                    return
                end
                slot.errors = string.sub(slot.errors .. chunk, -2000)
            end
        end)
        return child
    end

    local function fail(unit: Unit, message: string)
        table.insert(failures, { scenario = unit.scenario, seed = unit.seed, message = message })
        plan.ended(unit, nil)
    end

    -- Waits for the worker of the slot to end, and forgets it.
    local function bury(slot: Slot, child: process.ChildProcess): string
        local status = child:status()
        slot.child = nil
        local errors = if slot.errors ~= "" then `; it wrote: {slot.errors}` else ""
        return `the worker ended with code {status.code}{errors}`
    end

    -- The worker of the slot, started if need be, or nil when it cannot start: the seed failed.
    local function workerFor(slot: Slot, unit: Unit): process.ChildProcess?
        if slot.child ~= nil then
            return slot.child
        end
        local ok, started = pcall(start, slot)
        if ok then
            return started
        end
        fail(unit, `cannot start a worker with "{plan.program}": {started}`)
        return nil
    end

    local function decodeFailure(text: string): unknown
        return serde.decode("json", text)
    end

    -- Hands one seed to the worker and records what comes back.
    local function runUnit(slot: Slot, unit: Unit, child: process.ChildProcess)
        slot.unit, slot.since, slot.killed = unit, os.clock(), nil
        child.stdin:write(`{unit.scenario} {unit.seed}\n`)
        local answer = readAnswer(slot, child)
        if answer == nil then
            local ended = bury(slot, child)
            slot.unit = nil
            fail(unit, slot.killed or ended)
        elseif string.sub(answer, 1, #SweepFormat.OUTCOME_PREFIX) == SweepFormat.OUTCOME_PREFIX then
            local ok, outcome = pcall(decodeOutcome, string.sub(answer, #SweepFormat.OUTCOME_PREFIX + 1))
            if ok and outcome.scenario == unit.scenario and outcome.seed == unit.seed then
                slot.unit = nil
                table.insert(outcomes, outcome)
                plan.ended(unit, outcome)
            else
                child:kill()
                bury(slot, child)
                slot.unit = nil
                fail(unit, if ok then "the worker answered for another run" else `unreadable answer: {outcome}`)
            end
        else
            local ok, decoded = pcall(decodeFailure, string.sub(answer, #SweepFormat.FAILED_PREFIX + 1))
            local fields = if ok then asTable(decoded) else nil
            local message = if fields and type(fields.message) == "string" then fields.message else answer
            local ended = bury(slot, child)
            slot.unit = nil
            fail(unit, `{message} ({ended})`)
        end
    end

    -- Returns nothing, but says so: `pcall` then has a place for the error of a slot that broke.
    local function work(slot: Slot): string?
        while nextUnit <= #units do
            local unit = units[nextUnit]
            nextUnit += 1
            local child = workerFor(slot, unit)
            if child ~= nil then
                runUnit(slot, unit, child)
            end
        end
        local child = slot.child
        if child ~= nil then
            child.stdin:close()
            bury(slot, child)
        end
        return nil
    end

    for _ = 1, workers do
        local slot: Slot = { since = 0, errors = "", buffer = "" }
        table.insert(slots, slot)
        task.spawn(function()
            -- Whatever breaks in the hands of one slot is the failure of the seed it held, never
            -- a sweep that waits for ever.
            local ok, problem = pcall(work, slot)
            if not ok then
                local child, unit = slot.child, slot.unit
                if child ~= nil then
                    child:kill()
                    slot.child = nil
                end
                if unit ~= nil then
                    slot.unit = nil
                    fail(unit, `the sweep lost its worker: {problem}`)
                end
            end
            finished += 1
        end)
    end
    while finished < workers do
        task.wait(0.5)
        for _, slot in slots do
            local child, unit = slot.child, slot.unit
            local elapsed = os.clock() - slot.since
            if child ~= nil and unit ~= nil and slot.killed == nil and elapsed > plan.killAfter then
                slot.killed = `killed by the sweep after {math.floor(elapsed)} s of real time: its run passed its `
                    .. "limit and its own guard did not stop it"
                child:kill()
            end
        end
    end
    -- Seeds no slot took, if every slot broke down: failed too, never silently left out.
    for index = nextUnit, #units do
        fail(units[index], "never run: every worker of the sweep broke down")
    end
    return outcomes, failures
end

return sweepInParallel
