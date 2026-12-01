-- Types of the tiny spec runner. The assertion helper is plain Luau with no runtime API, so the
-- conformance cases that take it can run on a Roblox server as well as in Lune.

export type Expect = {
    -- Deep equality of two storable values.
    equal: (actual: unknown, expected: unknown, what: string?) -> (),
    truthy: (value: unknown, what: string?) -> (),
    near: (actual: number, expected: number, tolerance: number, what: string?) -> (),
    -- `fn` must throw; returns the error text.
    fails: (fn: () -> (), what: string?) -> string,
}

export type Spec = {
    test: (name: string, body: (expect: Expect) -> ()) -> (),
}

export type Result = {
    name: string,
    ok: boolean,
    message: string?,
}

-- Where the run of one spec file stands. `running` until its thread returns: `finished` when the
-- file returned a function and that function returned, `raised` when an error escaped every test
-- (the file failed to load, returned something else, or threw while declaring), `timedOut` when
-- the watchdog gave up on a thread still suspended.
export type FilePhase = "running" | "finished" | "raised" | "timedOut"

export type FileRun = {
    path: string,
    phase: FilePhase,
    results: { Result },
    -- tests whose body was entered, finished or not
    started: number,
    -- the test whose body is running, nil between two tests
    current: string?,
    -- the error that escaped every test, with its stack
    problem: string?,
}

export type RunOptions = {
    -- The module of a spec file, from its path. What a module returns is only known at run time:
    -- the runner checks it is a function before calling it.
    load: (path: string) -> unknown,
    -- How long a file may stay suspended before it is reported and the run goes on.
    watchdogSeconds: number,
    write: (text: string) -> (),
}

export type Summary = {
    files: number,
    started: number,
    passed: number,
    failed: number,
    -- the files that did not finish, in the order they ran
    unfinished: { FileRun },
}

return nil
