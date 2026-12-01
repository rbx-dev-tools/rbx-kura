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

return table.freeze({
    -- Long enough to survive two failed renewals; short enough that a dead holder's record is
    -- taken in 35 s.
    LEASE_SECONDS = 30,
    -- The renewal is the periodic save (E3): this is also the most a crash loses, and the longest
    -- a holder takes to see a release request.
    RENEW_PERIOD_SECONDS = 10,
    -- The most the renewals may take of the writes a player brings to the budget of the
    -- experience, 20 a minute (requirements section 0, E10): `RENEW_PERIOD_SECONDS` is chosen so
    -- that 60 / period stays under this share of them. The bench measures it on a full server
    -- (scenario `fullServerRenewals`).
    RENEW_BUDGET_SHARE = 0.35,
    -- While the request budget is low (E3), a periodic save waits for it, at most until this long
    -- after the last one: one retry still fits before the exits close, at the lease less its
    -- margin, and a taker, which waits the lease plus its margin, still sees a live holder.
    RENEW_STRETCH_SECONDS = 20,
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
    -- A fresh read before every write that may commit. Off since run 2 on the real service showed
    -- a commit from a cached read to be refused and run again; an instance can turn it on.
    FRESH_READ_BEFORE_WRITE = false,
    -- More than the 30 s of BindToClose plus a takeover plus retries (P4).
    LOAD_TIMEOUT_SECONDS = 90,
    -- How long a load waits for this server's own release of the same record.
    REJOIN_WAIT_SECONDS = 30,
    -- A release that cannot land is abandoned; the lease then ends by itself.
    RELEASE_GIVE_UP_SECONDS = 25,
    -- Of the 30 s of BindToClose.
    CLOSE_BUDGET_SECONDS = 25,
    -- Of that budget, how long the releases of a shutdown wait for the plug-ins to hand over
    -- what they hold (design 7.7).
    PLUGIN_CLOSE_SECONDS = 5,
    -- Between two looks of the shutdown at the sessions it waits for (E12): the most the close of
    -- a server is late on its last release.
    CLOSE_POLL_SECONDS = 0.1,
    -- How long before the time of an announced restart the server saves every record a second
    -- time (E8): one renewal period, so the save lands before that time on a slow data store and
    -- with a wall clock that disagrees with the platform's by some seconds. Nothing is released
    -- then: the restart may come much later, and the sessions go on until BindToClose.
    RESTART_SAVE_LEAD_SECONDS = 10,
    -- How long a release waits for a plug-in to free a slice that has collectors, as a
    -- transaction does once it is decided, and how often it looks. The same few seconds a
    -- shutdown gives the plug-ins.
    RESERVED_RELEASE_SECONDS = 5,
    RESERVED_RELEASE_POLL_SECONDS = 0.1,
})
