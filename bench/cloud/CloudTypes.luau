-- Types of the runner that takes the conformance suite to a real Roblox server through Open Cloud.
local CoreRunTypes = require("../realcore/CoreRunTypes")
local RealTypes = require("../conformance/real/RealTypes")

export type Headers = { [string]: string }

export type Request = {
    url: string,
    method: "GET" | "POST" | "PATCH" | "DELETE",
    headers: Headers,
    body: string?,
}

export type Response = { ok: boolean, statusCode: number, body: string }

-- What the runner needs from the outside world, so that a spec drives it with made-up answers and
-- a made-up clock.
export type Transport = {
    request: (request: Request) -> Response,
    wait: (seconds: number) -> (),
    clock: () -> number,
}

-- The Open Cloud key and the test place. They come from the environment and go nowhere else: not
-- into a file, not into anything printed.
export type Credentials = { key: string, universeId: string, placeId: string }

-- A Luau execution task as Open Cloud describes it. `path` names it for the next reads.
export type Task = {
    path: string,
    state: string,
    results: { unknown },
    error: string?,
}

-- A task run to its end. `state` is Open Cloud's (COMPLETE, FAILED, CANCELLED), or REFUSED (never
-- created), UNREADABLE (an answer this code cannot read), POLL_FAILED or TIMEOUT.
export type TaskRun = {
    state: string,
    error: string?,
    -- Every line the task printed, then the lines of the text it returned.
    lines: { string },
    seconds: number,
}

-- The records read from a task's lines.
export type Output = {
    cases: { RealTypes.CaseRecord },
    measures: { RealTypes.MeasureRecord },
    -- What the cases reported while they ran, in order.
    notes: { RealTypes.NoteRecord },
    -- Whether the task reached its end.
    done: boolean,
    -- Lines that carried the record prefix and could not be read.
    unreadable: number,
}

-- A case run on the fake, in Lune.
export type FakeResult = { name: string, ok: boolean, message: string? }

export type Verdict = "pass" | "fail" | "divergence" | "skipped" | "missing"

-- One line of the report: a case on the real service, set against the same case on the fake.
export type CaseRow = {
    name: string,
    verdict: Verdict,
    detail: string,
    seconds: number,
}

export type Cleanup = { deleted: { string }, failed: { string } }

-- The writes the runner made to the measurement keys from outside the server.
export type OutsideStats = {
    sent: number,
    failed: number,
    -- the first error a write raised, with its stack; a write the service refused raises none
    firstProblem: string?,
}

export type Report = {
    runId: string,
    -- True when the task ran on the simulated engine: nothing in the report comes from Roblox.
    simulated: boolean,
    -- True when the task ended, every case passed on both sides and the stores were deleted.
    ok: boolean,
    taskState: string,
    taskError: string?,
    taskSeconds: number,
    rows: { CaseRow },
    measures: { RealTypes.MeasureRecord },
    notes: { RealTypes.NoteRecord },
    -- The distinct error texts the data store calls of the cases raised.
    errors: { RealTypes.SeenError },
    unreadable: number,
    outside: OutsideStats,
    cleanup: Cleanup,
}

-- One task of the core suite, by the role it played.
export type CoreTask = { role: string, state: string, error: string?, seconds: number }

-- The report of a run of the core on real servers.
export type CoreReport = {
    runId: string,
    -- True when the tasks ran on simulated servers: nothing in the report comes from Roblox.
    simulated: boolean,
    -- True when every task ended, no scenario failed, the library reported no defect and the
    -- stores were deleted. A scenario that could not be decided does not make it false.
    ok: boolean,
    tasks: { CoreTask },
    judgement: CoreRunTypes.Judgement,
    unreadable: number,
    cleanup: Cleanup,
}

-- What a rojo project puts in the place it builds (`readPlaceMounts`): each folder it mounts with
-- the instance it becomes, and the suffixes of the files it leaves out.
export type PlaceMounts = {
    mounts: { { instance: string, path: string } },
    ignoredSuffixes: { string },
}

return nil
