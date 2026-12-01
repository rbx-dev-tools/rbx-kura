-- A per-player rate limit on the operations a game names (requirement E6): a small plugin on the
-- public hooks of the core (A14), with no zone and nothing in the save. Each player has a token
-- bucket, `burst` deep and refilled at `perMinute`; an operation that finds it empty is refused
-- with "Limited" and changes nothing, and so is the send of a gift whose debit is one of them. The
-- bucket is forgotten when the player's session ends.
--
-- The time is the server's local clock (`os.clock` through the services), which only measures
-- durations: that is all a bucket needs.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local RateLimitFormat = require("./RateLimitFormat")
local RateLimitTypes = require("./RateLimitTypes")
local refill = require("./refill")

local function createRateLimit(
    playerData: PlayerDataTypes.PlayerData,
    config: RateLimitTypes.Config
): RateLimitTypes.RateLimit
    local burst = config.burst or RateLimitFormat.BURST
    local rate = (config.perMinute or RateLimitFormat.PER_MINUTE) / 60
    if burst < 1 or rate <= 0 then
        error("a rate limit needs a burst of at least 1 and a positive rate", 0)
    end
    local counted: { [string]: boolean } = {}
    for _, name in config.operations do
        counted[name] = true
    end
    local clock = playerData.host.services.clocks.clock
    local buckets: { [PlayerDataTypes.Id]: RateLimitTypes.Bucket } = {}

    local function current(id: PlayerDataTypes.Id): RateLimitTypes.Bucket
        local bucket = buckets[id] or { tokens = burst, at = clock() }
        return refill(bucket, clock(), rate, burst)
    end

    local stopAllow = playerData.allow(function(request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
        local operation = request.operation
        -- The player's own gestures: an operation of the game, or the debit of a transfer the player
        -- sends (a gift, a deposit). An item given back (`restore`) is not one; a credit arriving is
        -- the sender's gesture, and the core never asks about it.
        local gesture = request.origin == "game" or request.origin == "debit"
        if operation == nil or not counted[operation] or not gesture then
            return nil
        end
        local bucket = current(request.id)
        if bucket.tokens < 1 then
            buckets[request.id] = bucket
            return "Limited"
        end
        buckets[request.id] = { tokens = bucket.tokens - 1, at = bucket.at }
        return nil
    end)
    local stopObserve = playerData.observe(function(id: PlayerDataTypes.Id): PlayerDataTypes.Cleanup?
        return function()
            buckets[id] = nil
        end
    end)

    return {
        remaining = function(id: PlayerDataTypes.Id): number
            return math.floor(current(id).tokens)
        end,
        stop = function()
            stopAllow()
            stopObserve()
            table.clear(buckets)
        end,
    }
end

return createRateLimit
