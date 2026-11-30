-- Types of the libraries: pieces that know nothing about player data.

export type Cleanup = () -> ()

-- A signal: any number of listeners, called in the order they connected.
export type Signal<T...> = {
    connect: (listener: (T...) -> ()) -> Cleanup,
    fire: (T...) -> (),
}

-- Starts `fn` after `seconds` and returns the function that cancels it.
export type Delay = (seconds: number, fn: () -> ()) -> Cleanup

-- Resumes a thread parked with `coroutine.yield`, at once, and passes it `arrived`: the thread form
-- of `task.spawn`, so the engine is the one that resumes it (requirement E12).
export type Resume = (waiter: thread, arrived: boolean) -> ()

-- A value that arrives once. Threads that wait for it are resumed when it does.
export type Gate<T> = {
    isOpen: () -> boolean,
    -- The value, once the gate is open.
    peek: () -> T?,
    -- Opens the gate and resumes every waiter, in the order they came. Later calls do nothing.
    open: (value: T) -> (),
    -- Yields until the gate opens.
    await: () -> T,
    -- Yields until the gate opens or `seconds` passed; nil when the time ran out first.
    awaitFor: (delay: Delay, seconds: number) -> T?,
}

-- One key's lane: at most one call in flight and one queued. `ask` returns the gate of the call
-- that will serve the request: the one it starts, or the queued one it joined.
export type Lane<K, R> = {
    ask: (kind: K) -> Gate<R>,
    busy: () -> boolean,
}

-- One reading of the two local clocks of a server.
export type Stamp = { clock: number, time: number }

export type Clocks = {
    clock: () -> number,
    time: () -> number,
}

return nil
