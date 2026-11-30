-- Types of a sweep: one scenario run over many seeds, and what is kept of it.
local InvariantTypes = require("../invariants/InvariantTypes")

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

-- A run that ended in an error instead of a report: a thread of the bench threw outside the
-- world, the run did not come to rest, it passed its limits, or its worker died or was killed.
-- It is in no summary, and it fails the sweep.
export type RunFailure = {
    scenario: string,
    seed: number,
    message: string,
}

return nil
