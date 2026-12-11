-- Every duration of the session protocol, in seconds (design 5.1). None is final: the bench fixes
-- them before version 1. These are where the sweeps start.

-- After a failed save: tried again at once, not at the next period.
local SAVE_RETRY_SECONDS: { number } = { 1, 2, 4, 8 }
table.freeze(SAVE_RETRY_SECONDS)
-- Between two looks at a record another server holds.
local LOAD_POLL_SECONDS: { number } = { 0.5, 1, 1, 2, 2 }
table.freeze(LOAD_POLL_SECONDS)
-- After a call of a load that failed.
local LOAD_RETRY_SECONDS: { number } = { 1, 2, 4 }
table.freeze(LOAD_RETRY_SECONDS)
-- The order of the ranks of `closeRank` (`SessionTypes.CloseRank`): the releases of a shutdown
-- start in this order, so the first in the queue the platform keeps for each call are the moves of
-- value (E4).
local CLOSE_ORDER: { [string]: number } = { value = 1, progress = 2, lock = 3 }
table.freeze(CLOSE_ORDER)

-- The renewal period a game may choose (option `renewSeconds`): the range the bench ran its
-- lease and renewal scenarios at with no violation (docs/bench.md, "The renewal period"). Under
-- 10 s the renewals of a full server would take more than `RENEW_BUDGET_SHARE` of the writes a
-- player brings; at 60 s a player whose server crashed waits about three minutes to load, and a
-- crash loses up to a minute: a period for records that are cheap to lose, such as the regions
-- of a world whose value moves only by trades.
local RENEW_PERIOD_MIN_SECONDS = 10
local RENEW_PERIOD_MAX_SECONDS = 60
-- The default period: the most a crash loses, and the longest a holder takes to see a release
-- request.
local RENEW_PERIOD_SECONDS = 10
-- The lease is this many periods: long enough to survive two failed renewals.
local LEASE_PERIODS = 3
-- A periodic save may wait for the request budget up to this many periods after the last one.
local STRETCH_PERIODS = 2
-- A load gives up this long after the lease of a holder it waits for: the 30 s of BindToClose,
-- the margin of a takeover, and retries.
local LOAD_TIMEOUT_BEYOND_LEASE_SECONDS = 60

return table.freeze({
    RENEW_PERIOD_MIN_SECONDS = RENEW_PERIOD_MIN_SECONDS,
    RENEW_PERIOD_MAX_SECONDS = RENEW_PERIOD_MAX_SECONDS,
    LEASE_PERIODS = LEASE_PERIODS,
    STRETCH_PERIODS = STRETCH_PERIODS,
    LOAD_TIMEOUT_BEYOND_LEASE_SECONDS = LOAD_TIMEOUT_BEYOND_LEASE_SECONDS,
    -- The lease a taker accepts from a record at most (`owner.lease`): that of the longest period.
    -- A larger stored value is read as this one, so a corrupt field cannot keep a record for ever.
    LEASE_MAX_SECONDS = RENEW_PERIOD_MAX_SECONDS * LEASE_PERIODS,
    -- The load timeout of the longest period.
    LOAD_TIMEOUT_MAX_SECONDS = RENEW_PERIOD_MAX_SECONDS * LEASE_PERIODS + LOAD_TIMEOUT_BEYOND_LEASE_SECONDS,
    -- The durations below at the default period; an instance uses those of its own period
    -- (`sessionTimes`, `context.times`). A dead holder's record is taken in 35 s.
    LEASE_SECONDS = RENEW_PERIOD_SECONDS * LEASE_PERIODS,
    RENEW_PERIOD_SECONDS = RENEW_PERIOD_SECONDS,
    -- The most the renewals may take of the writes a player brings to the budget of the
    -- experience, 20 a minute (requirements section 0, E10): `RENEW_PERIOD_SECONDS` is chosen so
    -- that 60 / period stays under this share of them. The bench measures it on a full server
    -- (scenario `fullServerRenewals`).
    RENEW_BUDGET_SHARE = 0.35,
    -- While the request budget is low (E3), a periodic save waits for it, at most until this long
    -- after the last one: one retry still fits before the exits close, at the lease less its
    -- margin, and a taker, which waits the lease plus its margin, still sees a live holder.
    RENEW_STRETCH_SECONDS = RENEW_PERIOD_SECONDS * STRETCH_PERIODS,
    -- Spreads the renewals of players who joined together: a period is shortened by up to this.
    RENEW_JITTER = 0.2,
    -- The holder stops letting value out this long before its lease ends.
    MOVE_MARGIN_SECONDS = 5,
    -- The taker waits the whole lease plus this.
    TAKEOVER_MARGIN_SECONDS = 5,
    -- Taken off the age credit of design 7.5, for stamps of the service that would disagree.
    SERVICE_CLOCK_TOLERANCE_SECONDS = 2,
    -- The age credit stays off until the real service is shown to stamp one key consistently.
    SERVICE_AGE_CREDIT = false,
    SAVE_RETRY_SECONDS = SAVE_RETRY_SECONDS,
    SAVE_RETRY_JITTER = 0.25,
    -- A call with no answer after this counts as Unknown, and the lane moves on.
    CALL_TIMEOUT_SECONDS = 20,
    LOAD_POLL_SECONDS = LOAD_POLL_SECONDS,
    LOAD_POLL_LAST_SECONDS = 4,
    LOAD_RETRY_SECONDS = LOAD_RETRY_SECONDS,
    LOAD_RETRY_LAST_SECONDS = 8,
    LOAD_RETRY_JITTER = 0.25,
    -- How long a value this server read may be served again to a transform (design 6.5).
    CACHE_WINDOW_SECONDS = 5,
    -- More than the 30 s of BindToClose plus a takeover plus retries (P4), at the default period.
    LOAD_TIMEOUT_SECONDS = RENEW_PERIOD_SECONDS * LEASE_PERIODS + LOAD_TIMEOUT_BEYOND_LEASE_SECONDS,
    -- How long a load waits for this server's own release of the same record.
    REJOIN_WAIT_SECONDS = 30,
    -- A release that cannot land is abandoned; the lease then ends by itself.
    RELEASE_GIVE_UP_SECONDS = 25,
    -- A release whose back-off would carry its next try past that time cuts the wait, once, so a
    -- last try still goes with this long left: a data store that answers in up to 3 s. A throttle
    -- that ends within the release then lets it land, where the whole back-off left the tail of the
    -- 25 s unused (bench, seed 27 of `matchEnd`: five tries turned back, the sixth not sent).
    RELEASE_LAST_TRY_SECONDS = 3,
    -- Of the 30 s of BindToClose.
    CLOSE_BUDGET_SECONDS = 25,
    -- Of that budget, how long the releases of a shutdown wait for the plug-ins to hand over
    -- what they hold (design 7.7).
    PLUGIN_CLOSE_SECONDS = 5,
    -- Between two looks of the shutdown at the sessions it waits for (E12): the most the close of
    -- a server is late on its last release.
    CLOSE_POLL_SECONDS = 0.1,
    CLOSE_ORDER = CLOSE_ORDER,
    -- How long before the time of an announced restart the server saves every record a second
    -- time (E8): one renewal period, so the save lands before that time on a slow data store and
    -- with a wall clock that disagrees with the platform's by some seconds. Nothing is released
    -- then: the restart may come much later, and the sessions go on until BindToClose.
    RESTART_SAVE_LEAD_SECONDS = RENEW_PERIOD_SECONDS,
    -- A release waits for a plug-in to free a slice that has collectors, as a transaction does
    -- once it is decided, at most one renewal period (`times.reservedWait`), and stops waiting
    -- while it still has this long for its own write: two tries and the back-off between them
    -- on a data store that answers in up to 3 s (3 + 1 + 3), and a margin. At the default
    -- period a shutdown can wait the whole period and still keep this (design 7.2).
    RELEASE_WRITE_SECONDS = 10,
    -- How often a release looks at the reserved slices while it waits.
    RESERVED_RELEASE_POLL_SECONDS = 0.1,
})
