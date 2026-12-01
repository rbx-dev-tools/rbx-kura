-- What the engine does when it resumes a thread the library closed (requirement A12): `callGame`
-- closes the coroutine of a game function that yielded, with `coroutine.close`, as the owner's
-- `noYield` does, so the rest of the function never runs. The engine still holds that thread in
-- its scheduler: after a `task.wait`, or when a data store call answers, it resumes it. Lune and
-- the bench's scheduler skip a dead thread and say nothing; the engine is measured here.
--
-- For each kind of yield, a thread is parked there and closed at once, then the task waits long
-- enough for the engine to resume it. The fields say whether the rest of the function ran, the
-- status of the thread afterwards, and whether the task itself went on. Whether the engine writes
-- an error line is read in the log of the task, between the two lines this case prints around each
-- kind ("closed ... before" and "after").
local RealTypes = require("../RealTypes")

-- Long enough for the engine to resume the thread: the wait inside is shorter.
local INNER_WAIT_SECONDS = 0.5
local OUTER_WAIT_SECONDS = 3

type Kind = { name: string, park: (context: RealTypes.MeasureContext) -> () }

local KINDS: { Kind } = {
    {
        name = "task.wait",
        park = function(context: RealTypes.MeasureContext)
            context.engine.wait(INNER_WAIT_SECONDS)
        end,
    },
    {
        name = "GetAsync",
        park = function(context: RealTypes.MeasureContext)
            context.store:GetAsync("closedThreadResumed")
        end,
    },
}

local measurement: RealTypes.Measurement = {
    name = "closedThreadResumed",
    question = "-",
    fake = "a closed thread the scheduler resumes later is skipped: nothing runs, nothing is reported",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine = context.engine
        local fields: { [string]: unknown } = {}
        local ranAny = false
        for _, kind in KINDS do
            local rest = { ran = false }
            local thread = coroutine.create(function()
                kind.park(context)
                rest.ran = true
            end)
            local resumed, problem = coroutine.resume(thread)
            local parked = coroutine.status(thread)
            local closed, closeProblem = coroutine.close(thread)
            engine.print(`closedThreadResumed: closed a thread parked in {kind.name}, before`)
            engine.wait(OUTER_WAIT_SECONDS)
            engine.print(`closedThreadResumed: closed a thread parked in {kind.name}, after`)
            ranAny = ranAny or rest.ran
            fields[kind.name] = {
                firstResume = if resumed then "ok" else `raised: {tostring(problem)}`,
                statusWhenParked = parked,
                close = if closed then "ok" else `raised: {tostring(closeProblem)}`,
                statusAfter = coroutine.status(thread),
                restRan = rest.ran,
                taskWentOn = true,
            }
        end
        local reading = if ranAny
            then "the rest of a closed thread ran when the engine resumed it: callGame must not rely on the close"
            else "the rest of a closed thread never ran, and the task went on; read the task log between the lines of this case for an engine error"
        return { reading = reading, fields = fields }
    end,
}

return measurement
