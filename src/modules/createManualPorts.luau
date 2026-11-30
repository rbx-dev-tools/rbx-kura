-- Clocks, tasks and a report with a manual time, for the specs of the modules: nothing moves
-- until the spec calls `advance`. The three tables have the shapes of the core's `Services`. The
-- modules that keep timers of their own (switches, audit) take these as plain functions, beside
-- the instance of the core they register on, so a spec moves their time alone, and can move one
-- of the two clocks without the other (`jump`), which the memory world of `src/testing` cannot.
--
-- A thread started by `spawn` runs at once, up to its first wait, as `task.spawn` does. A thread
-- that raises is recorded in `errors` and stops nothing else.

type Timer = { at: number, order: number, run: (() -> ())?, thread: thread?, started: number }

export type ManualPorts = {
    clocks: {
        clock: () -> number,
        time: () -> number,
    },
    tasks: {
        spawn: (fn: () -> ()) -> (),
        delay: (seconds: number, fn: () -> ()) -> () -> (),
        wait: (seconds: number) -> number,
    },
    report: {
        warn: (message: string) -> (),
        count: (name: string, amount: number) -> (),
    },
    -- Lets `seconds` pass and runs what was waiting, in the order of the times it waited for.
    advance: (seconds: number) -> (),
    -- Moves one clock alone, as a freeze or a correction of the wall clock does.
    jump: (which: "clock" | "time", seconds: number) -> (),
    now: () -> number,
    warnings: { string },
    counts: { [string]: number },
    errors: { string },
}

local function createManualPorts(): ManualPorts
    local now = 0
    local clockOffset, timeOffset = 1000, 1796054400
    local timers: { Timer } = {}
    local order = 0
    local warnings: { string } = {}
    local counts: { [string]: number } = {}
    local errors: { string } = {}

    local function resume(thread: thread, ...: number)
        local ok, problem = coroutine.resume(thread, ...)
        if not ok then
            table.insert(errors, debug.traceback(thread, tostring(problem)))
        end
    end

    local function schedule(seconds: number, run: (() -> ())?, thread: thread?): Timer
        order += 1
        local timer: Timer =
            { at = now + math.max(0, seconds), order = order, run = run, thread = thread, started = now }
        table.insert(timers, timer)
        return timer
    end

    -- The timer due first at or before `limit`, removed from the list.
    local function takeDue(limit: number): Timer?
        local best: number? = nil
        for index, timer in timers do
            local current = if best ~= nil then timers[best] else nil
            if timer.at <= limit then
                if
                    current == nil
                    or timer.at < current.at
                    or (timer.at == current.at and timer.order < current.order)
                then
                    best = index
                end
            end
        end
        if best == nil then
            return nil
        end
        return table.remove(timers, best)
    end

    local function advance(seconds: number)
        local limit = now + seconds
        while true do
            local timer = takeDue(limit)
            if timer == nil then
                break
            end
            now = math.max(now, timer.at)
            if timer.run ~= nil then
                resume(coroutine.create(timer.run))
            elseif timer.thread ~= nil then
                resume(timer.thread, now - timer.started)
            end
        end
        now = limit
    end

    return {
        clocks = {
            clock = function(): number
                return clockOffset + now
            end,
            -- os.time counts whole seconds.
            time = function(): number
                return math.floor(timeOffset + now)
            end,
        },
        tasks = {
            spawn = function(fn: () -> ())
                resume(coroutine.create(fn))
            end,
            delay = function(seconds: number, fn: () -> ()): () -> ()
                local timer = schedule(seconds, fn, nil)
                return function()
                    local index = table.find(timers, timer)
                    if index ~= nil then
                        table.remove(timers, index)
                    end
                end
            end,
            wait = function(seconds: number): number
                schedule(seconds, nil, coroutine.running())
                return coroutine.yield()
            end,
        },
        report = {
            warn = function(message: string)
                table.insert(warnings, message)
            end,
            count = function(name: string, amount: number)
                counts[name] = (counts[name] or 0) + amount
            end,
        },
        advance = advance,
        jump = function(which: "clock" | "time", seconds: number)
            if which == "clock" then
                clockOffset += seconds
            else
                timeOffset += seconds
            end
        end,
        now = function(): number
            return now
        end,
        warnings = warnings,
        counts = counts,
        errors = errors,
    }
end

return createManualPorts
