-- Types of the request budget (requirement E3, design 23.4).

-- How much a write of the library can wait. `urgent` never waits: a release, a receipt, a load, a
-- retry after a failure, a save at the end of what its lease allows. `changed` is a periodic save
-- that carries changes, `renewal` one that carries none.
export type Class = "urgent" | "changed" | "renewal"

-- Whose limit a throttle code names (requirements section 0).
export type ThrottleLevel = "server" | "experience"

export type Budget = {
    -- How many seconds a write of this class must still wait: 0 when it may leave now. Never
    -- between 0 and the least wait, so a caller that waits and asks again cannot spin.
    waitFor: (class: Class) -> number,
    -- Counts a write that leaves, whatever its class.
    spend: () -> (),
    -- A request met a throttle code: the writes that can wait stay back for a while.
    throttled: (level: ThrottleLevel) -> (),
    -- The writes counted over the last window, and how many the library allows itself in one.
    used: () -> number,
    allowance: () -> number,
}

return nil
