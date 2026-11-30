-- Types of a sweep: one scenario run over many seeds, and what is kept of it.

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
    -- Over the seeds, the largest share the writes of a held server took of the write budget of
    -- the experience and of its own, and the requests that met a throttle code (E10).
    maxWriteShare: number,
    maxServerWriteShare: number,
    throttled: number,
    -- Virtual seconds simulated and scheduler steps taken, over all seeds.
    virtualSeconds: number,
    steps: number,
}

return nil
