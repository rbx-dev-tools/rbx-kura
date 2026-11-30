-- A request budget that refills continuously at `perMinute()` and holds at most one minute's worth.
-- It starts full. The rate is read at every use, because it follows the number of players.
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")

local function createTokenBucket(scheduler: SimTypes.Scheduler, perMinute: () -> number): DataStoreTypes.TokenBucket
    local tokens = perMinute()
    local refilledAt = scheduler.now()

    local function refill()
        local now = scheduler.now()
        local rate = perMinute()
        tokens = math.min(rate, tokens + (now - refilledAt) * rate / 60)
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
