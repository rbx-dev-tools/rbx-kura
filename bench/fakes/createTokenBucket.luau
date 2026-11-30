-- A request budget that refills continuously at `perMinute()`. It starts with `startMinutes` of
-- that rate and never holds more than `capMinutes` of it (one minute each when not given). The rate
-- is read at every use, because it follows the number of players.
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")

local function createTokenBucket(
    scheduler: SimTypes.Scheduler,
    perMinute: () -> number,
    startMinutes: number?,
    capMinutes: number?
): DataStoreTypes.TokenBucket
    local cap = capMinutes or 1
    local tokens = perMinute() * math.min(startMinutes or 1, cap)
    local refilledAt = scheduler.now()

    local function refill()
        local now = scheduler.now()
        local rate = perMinute()
        tokens = math.min(rate * cap, tokens + (now - refilledAt) * rate / 60)
        refilledAt = now
    end

    return {
        available = function(): number
            refill()
            return tokens
        end,
        take = function(count: number): boolean
            refill()
            if tokens < count then
                return false
            end
            tokens -= count
            return true
        end,
        secondsUntil = function(count: number): number
            refill()
            if tokens >= count then
                return 0
            end
            return (count - tokens) * 60 / perMinute()
        end,
    }
end

return createTokenBucket
