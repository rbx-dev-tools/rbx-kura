-- Types of the swarm soups (`soupSwarm`, `tradeSoupSwarm`): each seed draws, per kind of fault,
-- whether it is off or at one of three levels (swarm testing, an idea of sert's `vopr`, credited in
-- docs/bench.md).

export type SwarmLevel = "off" | "low" | "mid" | "high"

-- The level of each kind of fault for one seed. `cache` is how long a cached value lives (off:
-- the measured 0 to 4 seconds; above, a longer floor, so more reads are stale); `clockJump` is how
-- many times a server's `os.time` jumps.
export type Swarm = {
    error: SwarmLevel,
    committedError: SwarmLevel,
    lateCommit: SwarmLevel,
    delay: SwarmLevel,
    freeze: SwarmLevel,
    crash: SwarmLevel,
    cache: SwarmLevel,
    messageLoss: SwarmLevel,
    rerunTransform: SwarmLevel,
    clockJump: SwarmLevel,
}

-- A value per level, for one knob of the swarm (`SwarmFormat`).
export type ByLevel = {
    off: number,
    low: number,
    mid: number,
    high: number,
}

return nil
