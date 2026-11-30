-- Constants of the stand-in host. The durations are the starting values of design 5.1, so a
-- scenario meets the same waits as it will on the core.
local SAVE_RETRY_SECONDS: { number } = { 1, 2, 4, 8 }
table.freeze(SAVE_RETRY_SECONDS)

return table.freeze({
    PLAYER_STORE = "standin.player",
    WORLD_STORE = "standin.world",
    LEASE_SECONDS = 30,
    EXIT_MARGIN_SECONDS = 5,
    -- The lease plus the takeover margin: how long a holder must stay still before it is taken.
    TAKEOVER_SECONDS = 35,
    RENEW_PERIOD_SECONDS = 10,
    SAVE_RETRY_SECONDS = SAVE_RETRY_SECONDS,
    LOAD_POLL_SECONDS = 1,
    LOAD_TIMEOUT_SECONDS = 90,
    RELEASE_GIVE_UP_SECONDS = 25,
    -- How long a save waits for the one in flight before it looks again.
    LANE_POLL_SECONDS = 1 / 30,
})
