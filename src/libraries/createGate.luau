-- A value that arrives once, and the threads waiting for it. A waiter is a parked coroutine,
-- woken by `open` through `resume`, the thread form of the injected `task.spawn` (requirement
-- E12): the engine resumes the thread itself, so when a script, a task or a `BindToClose`
-- callback ends in it, the engine sees it end. A `coroutine.resume` from the thread that opens
-- the gate would take the end of the waiter for itself, and the engine would never learn of it.
--
-- `task.spawn` runs the thread at once, before `open` returns, so what a waiter records comes
-- before anything the opener does next. An error in a woken waiter is the port's to report.
local LibraryTypes = require("./LibraryTypes")

type Waiter = { thread: thread, waiting: boolean }

local function createGate<T>(resume: LibraryTypes.Resume): LibraryTypes.Gate<T>
    local opened = false
    local held: T? = nil
    local waiters: { Waiter } = {}

    local function wake(waiter: Waiter, arrived: boolean)
        if not waiter.waiting then
            return
        end
        waiter.waiting = false
        resume(waiter.thread, arrived)
    end

    local function park(): Waiter
        local waiter: Waiter = { thread = coroutine.running(), waiting = true }
        table.insert(waiters, waiter)
        return waiter
    end

    local function open(value: T)
        if opened then
            return
        end
        opened = true
        held = value
        local resumed = waiters
        waiters = {}
        for _, waiter in resumed do
            wake(waiter, true)
        end
    end

    local function awaitAsync(): T
        if not opened then
            park()
            coroutine.yield()
        end
        -- The cast states what `opened` proves: the gate holds a value of T, which may itself be nil.
        return held :: T
    end

    local function awaitForAsync(delay: LibraryTypes.Delay, seconds: number): T?
        if opened then
            return held
        end
        local waiter = park()
        local cancel = delay(seconds, function()
            wake(waiter, false)
        end)
        local arrived: unknown = coroutine.yield()
        cancel()
        if arrived == true then
            return held
        end
        return nil
    end

    return {
        isOpen = function(): boolean
            return opened
        end,
        peek = function(): T?
            return held
        end,
        open = open,
        awaitAsync = awaitAsync,
        awaitForAsync = awaitForAsync,
    }
end

return createGate
