-- Types of the simulation core: random source, scheduler, clocks and the recorded history.

export type Prng = {
    -- A number in [0, 1).
    next: () -> number,
    -- An integer in [min, max].
    integer: (min: number, max: number) -> number,
    -- A number in [min, max).
    range: (min: number, max: number) -> number,
    -- True with probability `chance`.
    chance: (chance: number) -> boolean,
}

-- What an explored stream asks for each choice it draws: a value in [0, width - 1].
export type Chooser = (width: number) -> number

-- The draws of one stream in a run, each the 32-bit integer behind one `next()` (the number is
-- that integer over 2^32). A stream that reads a tape past its end draws 0.
export type Tape = { number }

-- One choice of an explored stream: the value taken among `width`.
export type Choice = { value: number, width: number }

export type Failure = {
    at: number,
    owner: string,
    message: string,
}

-- The arguments handed to a thread are opaque to the scheduler, which only forwards them, so `any`
-- is the honest type for them.
export type Scheduler = {
    -- Virtual seconds since the start of the run. Only the scheduler moves it.
    now: () -> number,
    -- The owner (a server name, the service or the director) of the running thread.
    owner: () -> string,
    -- Starts `fn(...)` as a new thread of `owner`. It first runs on a later step, never inside this call.
    spawn: (owner: string, fn: (...any) -> (), ...any) -> thread,
    -- Resumes the suspended thread `co` with `...` after `delay` seconds, as a thread of `owner`.
    schedule: (owner: string, delay: number, co: thread, ...any) -> (),
    -- Suspends the running thread for `seconds`. The wake belongs to `owner` (the running owner by
    -- default): a frozen owner's wake is held, a dead owner's wake never happens.
    sleep: (seconds: number, owner: string?) -> number,
    -- The thread never wakes from a sleep again.
    cancel: (co: thread) -> (),
    -- Every thread of `owner` stops where it stands until `thaw`.
    freeze: (owner: string) -> (),
    -- The held threads of `owner` become due now, in a seeded random order.
    thaw: (owner: string) -> (),
    -- Every thread of `owner` is dropped where it stands, for good.
    kill: (owner: string) -> (),
    isFrozen: (owner: string) -> boolean,
    isDead: (owner: string) -> boolean,
    -- Steps until nothing can wake, or until the next wake is past `untilTime` (time then stops
    -- exactly at `untilTime`). `guard`, when given, is called every `SimFormat.GUARD_STEPS` steps
    -- and may throw to abandon the run: what keeps a run that never ends from running for ever.
    run: (untilTime: number?, guard: (() -> ())?) -> (),
    -- Errors thrown by threads, in order. A thread that throws is ended.
    failures: { Failure },
    steps: () -> number,
}

export type Clock = {
    -- `os.clock()` of the server: a local duration counter, with the server's drift.
    clock: () -> number,
    -- `os.time()` of the server: wall time with the server's offset and drift.
    time: () -> number,
    -- How many true seconds a local duration lasts on this server.
    trueSeconds: (localSeconds: number) -> number,
    -- Steps the wall clock (a time correction, a misconfigured host).
    setOffset: (seconds: number) -> (),
    -- Moves the wall clock by `seconds` from where it stands, forward or back, at this instant.
    jump: (seconds: number) -> (),
}

export type ClockOptions = {
    -- Seconds added to the wall clock.
    offset: number?,
    -- Relative rate error: 0.001 runs one second fast every thousand.
    drift: number?,
    -- What `os.clock()` reads at the start of the run.
    uptime: number?,
}

-- What a caller gives to record one line of history. Every kind uses a subset of the fields.
export type EventFields = {
    kind: string,
    server: string?,
    user: number?,
    other: number?,
    store: string?,
    key: string?,
    id: string?,
    amount: number?,
    result: string?,
    detail: string?,
    ghost: boolean?,
    value: unknown?,
    -- A commit: when the call that wrote it was made on its server. Not printed by `formatHistory`.
    calledAt: number?,
}

-- One line of the recorded history: the fields, numbered and dated by the true (virtual) time.
export type Event = EventFields & {
    seq: number,
    t: number,
}

export type History = {
    events: { Event },
    record: (fields: EventFields) -> (),
}

return nil
