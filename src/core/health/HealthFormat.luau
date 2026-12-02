-- The thresholds of the health of the data stores (requirement A32, design 32.3). Not options: a
-- game reads the state and decides what to do with it, so there is nothing to trade.

return table.freeze({
    -- The calls and the incidents are counted over this long: ProfileStore's window for its
    -- critical state (`IsCriticalState`, 5 issues in 120 s).
    WINDOW_SECONDS = 120,
    -- From this many incidents in the window, the stores are degraded: one alone is the noise of
    -- a busy service, two say that something keeps failing.
    DEGRADED_INCIDENTS = 2,
    -- From this many incidents in the window, ProfileStore's figure, and when they are at least
    -- this share of the calls, the stores are out: a full server that saves a hundred times in two
    -- minutes and meets five throttles is degraded, not out.
    OUTAGE_INCIDENTS = 5,
    OUTAGE_SHARE = 0.5,
})
