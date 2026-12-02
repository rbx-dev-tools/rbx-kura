-- Types of the libraries: pieces that know nothing about player data.

export type Cleanup = () -> ()

-- A signal: any number of listeners, called in the order they connected.
export type Signal<T...> = {
    connect: (listener: (T...) -> ()) -> Cleanup,
    -- Connects for the next fire only; the cleanup disconnects it before that.
    once: (listener: (T...) -> ()) -> Cleanup,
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
    awaitAsync: () -> T,
    -- Yields until the gate opens or `seconds` passed; nil when the time ran out first.
    awaitForAsync: (delay: Delay, seconds: number) -> T?,
}

-- One key's lane: at most one call in flight and one queued. `ask` returns the gate of the call
-- that will serve the request: the one it starts, or the queued one it joined.
export type Lane<K, R> = {
    ask: (kind: K) -> Gate<R>,
    busy: () -> boolean,
}

-- What `ListKeysAsync`, `ListVersionsAsync` and the other listings of a data store return: one page
-- at a time, the next one asked of the service. The methods take the pages object itself.
export type Pages<T> = {
    IsFinished: boolean,
    GetCurrentPage: (self: Pages<T>) -> { T },
    AdvanceToNextPageAsync: (self: Pages<T>) -> (),
}

-- What `readPagesAsync` gives: every item of the pages it could read, in order, and why it stopped
-- early, if it did. `failure` is the error of the last try of the page that could not be had.
export type PagesRead<T> = {
    items: { T },
    complete: boolean,
    failure: Failure?,
}

-- One reading of the two local clocks of a server.
export type Stamp = { clock: number, time: number }

export type Clocks = {
    clock: () -> number,
    time: () -> number,
}

-- How strict `isStorable` is. `refuseBuffers` refuses a buffer anywhere in the value, for a slice
-- whose stored form must stay readable as JSON by tools that do not decode buffers.
-- `known` holds frozen tables already checked whole, which the walk skips (design 19.4), and
-- `heights` how many tables deep each of them is, so a skipped table still counts for the depth.
-- `maxDepth` refuses a value nested deeper than that many tables, and `located` puts the path of
-- what is wrong in front of the reason (requirement I6).
export type StorableOptions = {
    refuseBuffers: boolean?,
    known: { [unknown]: number }?,
    heights: { [unknown]: number }?,
    maxDepth: number?,
    located: boolean?,
}

-- A value that isStorable accepts, as a type: what a match over the kinds of a stored value covers.
export type Storable = number | string | boolean | buffer | { [unknown]: Storable }

-- How a call of game code failed: it raised, or it yielded where it must not (requirement A12).
-- Both names are reasons of `KuraTypes.Reason`, so a caller refuses with `failure.kind`.
export type FailureKind = "Raised" | "Yielded"

-- An error caught by `safeCall` or `callGame`: its message, and the stack of the place it was
-- raised (or of the thread where it yielded), taken while that stack still existed. `traceback`
-- starts with the message.
export type Failure = { kind: FailureKind, message: string, traceback: string }

-- What `callWithin` answers: the value the call returned, the failure it raised with its stack,
-- or no answer within the time it was given.
export type CallAnswer<R> =
    { status: "returned", value: R }
    | { status: "raised", failure: Failure }
    | { status: "timeout" }

return nil
