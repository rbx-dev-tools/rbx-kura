-- Types of a sweep: one scenario run over many seeds, and what is kept of it.
local AdapterTypes = require("../adapters/AdapterTypes")
local InvariantTypes = require("../invariants/InvariantTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local process = require("@lune/process")

export type ScenarioSummary = {
    scenario: string,
    adapter: string,
    seeds: number,
    -- False when the adapter lacks a capability the scenario needs.
    applicable: boolean,
    -- The capability that is missing, when not applicable.
    missing: string?,
    -- Violations over all seeds, by requirement id, and the seeds in which each id was breached.
    violations: { [string]: number },
    failingSeeds: { [string]: { number } },
    -- Breaches of requirements the mode of the library does not state (C3), by id: counted, never
    -- a failure of the sweep.
    outside: { [string]: number },
    -- Violations over all seeds, by rule ("id: rule").
    rules: { [string]: number },
    -- One example of each breached rule, with the seed to replay.
    examples: { [string]: string },
    -- Over the seeds, of the longest stale window of each seed, in seconds.
    maxStaleSeconds: number,
    medianStaleSeconds: number,
    -- Seeds with at least one stale window.
    staleSeeds: number,
    -- Over the seeds, of the worst loss of each seed.
    maxDataLostSeconds: number,
    medianDataLostSeconds: number,
    maxDataLostActions: number,
    itemsLost: number,
    coinsDuplicated: number,
    coinsDestroyed: number,
    -- Coins of transfers still waiting in an outbox or an inbox at rest: neither lost nor doubled.
    coinsInTransit: number,
    -- Records still prepared for a transaction at rest, before the rest pass resolves them.
    preparedAtRest: number,
    loads: number,
    loadFailures: number,
    kicks: number,
    maxLoadSeconds: number,
    maxShutdownSeconds: number,
    shutdownsKilled: number,
    erroredWrites: number,
    erroredWritesRecognised: number,
    recognisesOwnWrite: boolean,
    releases: number,
    releasesMisreported: number,
    threadErrors: number,
    -- Over the seeds, the largest share the writes of a held server took of the write budget of
    -- the experience and of its own, and the requests that met a throttle code (E10).
    maxWriteShare: number,
    maxServerWriteShare: number,
    throttled: number,
    -- Virtual seconds simulated and scheduler steps taken, over all seeds.
    virtualSeconds: number,
    steps: number,
}

-- What one seed of one scenario gives the summary: the verdicts and measures of its run, and its
-- length. The summary of a sweep folds these in the order of the seeds, whichever process ran
-- them, so a sweep split over workers writes the same report as one run in a single process.
export type SeedOutcome = {
    scenario: string,
    seed: number,
    violations: { InvariantTypes.Violation },
    metrics: InvariantTypes.Metrics,
    -- Virtual seconds until rest, and scheduler steps.
    seconds: number,
    steps: number,
    -- Real seconds the run and its checks took on the host: for progress lines, never in a report.
    hostSeconds: number,
}

-- A requirement a scenario breached on an adapter that `ExpectedBreachFormat` does not list for it:
-- with `--expected`, what fails the sweep. `seeds` are the seeds to replay.
export type UnexpectedBreach = { scenario: string, requirement: string, seeds: { number } }

-- One seed of one scenario: the unit of work of a sweep.
export type Unit = { scenario: string, seed: number }

-- A run that ended without an outcome. It is in no summary, and it fails the sweep. Its kind says
-- what happened, and the fields of each kind what is known of it (`describeFailure` writes it):
--
-- - `runError`: a thread of the bench threw outside the world; `message` is its error.
-- - `timeLimit`, `heapLimit`, `notAtRest`: the run was abandoned (`ScenarioTypes.RunAbandoned`).
-- - `died`: the worker ended without answering; its exit code when it came, and the end of its
--   error output.
-- - `killed`: the run passed `killAfter` real seconds and the sweep killed its worker: the guard
--   of the run could not act (a thread that never yields).
-- - `unreadable`: the worker answered a line that cannot be read: its start, and why.
-- - `wrongRun`: the worker answered for another seed.
-- - `cannotStart`: no worker could be started with `program`.
-- - `lostWorker`: talking to the worker failed in the sweep itself.
-- - `neverRun`: no worker of the sweep was left to run the seed.
export type RunFailure =
    { kind: "runError", scenario: string, seed: number, message: string }
    | { kind: "timeLimit", scenario: string, seed: number, seconds: number }
    | { kind: "heapLimit", scenario: string, seed: number, megabytes: number }
    | { kind: "notAtRest", scenario: string, seed: number, virtualSeconds: number }
    | { kind: "died", scenario: string, seed: number, code: number?, errors: string }
    | { kind: "killed", scenario: string, seed: number, afterSeconds: number }
    | { kind: "unreadable", scenario: string, seed: number, line: string, problem: string }
    | { kind: "wrongRun", scenario: string, seed: number, answeredScenario: string, answeredSeed: number }
    | { kind: "cannotStart", scenario: string, seed: number, program: string, problem: string }
    | { kind: "lostWorker", scenario: string, seed: number, problem: string }
    | { kind: "neverRun", scenario: string, seed: number }

-- What a worker answers for one seed, once read (`decodeAnswer`), and how a seed ends in a sweep.
export type WorkerAnswer = { kind: "outcome", outcome: SeedOutcome } | { kind: "failed", failure: RunFailure }

-- A worker process of a sweep, and what was read of it so far.
export type Worker = {
    child: process.ChildProcess,
    -- Output not yet cut into lines.
    buffer: string,
    -- The end of its error output, for a worker that dies, and whether that output has ended.
    errors: string,
    errorsEnded: boolean,
}

-- Where one slot of a sweep stands: no worker (the next seed starts one), a worker that answered
-- and waits for its next seed, a worker running a seed since a time of `os.clock`, or no seed left.
export type SlotState =
    { kind: "idle" }
    | { kind: "ready", worker: Worker }
    | { kind: "running", worker: Worker, unit: Unit, since: number }
    | { kind: "done" }

export type Slot = { state: SlotState }

-- How `sweepInParallel` runs its seeds.
export type Plan = {
    -- The program and the arguments that start one worker.
    program: string,
    arguments: { string },
    jobs: number,
    -- Real seconds a run may take before the sweep kills its worker.
    killAfter: number,
    -- Told once of every seed that ended, in the order they end, with its outcome or nil: for
    -- progress lines. An error it raises is raised by the sweep once every worker has ended.
    ended: (unit: Unit, outcome: SeedOutcome?) -> (),
}

-- A sweep, as `runSweep` takes it.
export type Request = {
    adapterName: string,
    adapter: AdapterTypes.Adapter,
    scenarios: { ScenarioTypes.Scenario },
    seeds: number,
    cacheOff: boolean,
    limits: ScenarioTypes.RunLimits,
    jobs: number,
    -- The program that runs a worker: Lune.
    lune: string,
    -- Real seconds after which the sweep kills a worker that is still in the same run.
    killAfter: number,
    say: (line: string) -> (),
}

-- What the writes of the core's sessions carried in one run (`countSaves`): the counts
-- `saves.empty`, `saves.changed`, `saves.asked` and `saves.release` of every server, and the minutes of the
-- sessions, from the commits of each held key (see `countSaves`).
export type SaveTally = {
    empty: number,
    changed: number,
    asked: number,
    release: number,
    sessionMinutes: number,
}

return nil
