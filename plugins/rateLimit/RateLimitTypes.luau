-- Types of the rate limit plugin: a per-player limit on the operations a game names (requirement
-- E6), built on the public `allow` hook of the core (A14) and nothing else.
local PlayerDataTypes = require("../../src/PlayerDataTypes")

export type Config = {
    -- The operations that count, by name: the gestures that write at once or move value between
    -- players (a trade, a gift, a deposit). Every other request passes.
    operations: { string },
    -- Requests a player may make per minute once the burst is spent. RateLimitFormat when absent.
    perMinute: number?,
    -- Requests a player may make at once, after a quiet while.
    burst: number?,
}

-- The tokens one player has left, and when they were counted.
export type Bucket = { tokens: number, at: number }

export type RateLimit = {
    -- The requests a player may make now; the burst for a player who made none.
    remaining: (id: PlayerDataTypes.Id) -> number,
    -- Removes the hook and forgets every player.
    stop: () -> (),
}

return nil
