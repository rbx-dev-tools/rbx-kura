-- The knobs of the swarm soups (`soupSwarm`, `tradeSoupSwarm`), one value per level. A seed draws
-- each kind's level once, before the story starts (`drawSwarm`), with the weights sert's `vopr`
-- gives its four levels (55, 25, 14, 6: off more than half the time, so a fault that hides
-- another is off in many seeds; credited in docs/bench.md). None of these values was measured:
-- they spread the seeds between a quiet run and a stormy one.
local SwarmTypes = require("./SwarmTypes")

type ByLevel = SwarmTypes.ByLevel

local WEIGHTS: ByLevel = { off = 55, low = 25, mid = 14, high = 6 }

-- The share of the data store calls a rule of the whole run hits, by kind. Off adds no rule.
local ERROR_CHANCE: ByLevel = { off = 0, low = 0.01, mid = 0.03, high = 0.08 }
local COMMITTED_ERROR_CHANCE: ByLevel = { off = 0, low = 0.01, mid = 0.03, high = 0.08 }
local LATE_COMMIT_CHANCE: ByLevel = { off = 0, low = 0.01, mid = 0.03, high = 0.08 }
local DELAY_CHANCE: ByLevel = { off = 0, low = 0.02, mid = 0.05, high = 0.15 }
local RERUN_CHANCE: ByLevel = { off = 0, low = 0.05, mid = 0.2, high = 0.5 }
-- The extra seconds of a delayed call.
local DELAY_SECONDS: ByLevel = { off = 0, low = 1, mid = 3, high = 8 }
-- The shortest life of a cached value, in seconds; the longest stays the measured 4.
local CACHE_MIN_SECONDS: ByLevel = { off = 0, low = 2, mid = 3, high = 4 }
-- The chance that one delivery of a message is lost.
local MESSAGE_LOSS: ByLevel = { off = 0, low = 0.1, mid = 0.3, high = 0.7 }
-- How many times a server's `os.time` jumps in the run.
local CLOCK_JUMPS: ByLevel = { off = 0, low = 1, mid = 3, high = 6 }

-- `soupSwarm`: out of the hundred values a step of the soup rolls, how many crash a server,
-- freeze one, and start a short outage (`soup` itself: 3, 5 and 3).
local SOUP_CRASH_ROLLS: ByLevel = { off = 0, low = 1, mid = 3, high = 6 }
local SOUP_FREEZE_ROLLS: ByLevel = { off = 0, low = 2, mid = 5, high = 10 }
local SOUP_OUTAGE_ROLLS: ByLevel = { off = 0, low = 1, mid = 3, high = 6 }

-- `tradeSoupSwarm`: how many servers crash and freeze at most (`tradeSoup` itself: 1 and 2). The
-- trade soup does not replace a server that crashed, so one of its three always stays up.
local TRADE_CRASHES: ByLevel = { off = 0, low = 1, mid = 2, high = 2 }
local TRADE_FREEZES: ByLevel = { off = 0, low = 1, mid = 2, high = 4 }

return table.freeze({
    WEIGHTS = WEIGHTS,
    ERROR_CHANCE = ERROR_CHANCE,
    COMMITTED_ERROR_CHANCE = COMMITTED_ERROR_CHANCE,
    LATE_COMMIT_CHANCE = LATE_COMMIT_CHANCE,
    DELAY_CHANCE = DELAY_CHANCE,
    RERUN_CHANCE = RERUN_CHANCE,
    DELAY_SECONDS = DELAY_SECONDS,
    CACHE_MIN_SECONDS = CACHE_MIN_SECONDS,
    MESSAGE_LOSS = MESSAGE_LOSS,
    CLOCK_JUMPS = CLOCK_JUMPS,
    -- How far one jump moves the wall clock, forward or back, at most, in seconds: past the lease
    -- of a session (30 s) and past the longest one a game may set (180 s).
    CLOCK_JUMP_SECONDS = 300,
    -- When the jumps fall: within this many seconds of the start, while the story still runs.
    CLOCK_JUMP_SPAN_SECONDS = 600,
    SOUP_CRASH_ROLLS = SOUP_CRASH_ROLLS,
    SOUP_FREEZE_ROLLS = SOUP_FREEZE_ROLLS,
    SOUP_OUTAGE_ROLLS = SOUP_OUTAGE_ROLLS,
    TRADE_CRASHES = TRADE_CRASHES,
    TRADE_FREEZES = TRADE_FREEZES,
})
