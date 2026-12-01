-- A token bucket, one step (requirement E6): the tokens of `bucket` at `now`, refilled at `rate`
-- per second up to `burst`. Pure: the caller keeps the bucket it returns.
local RateLimitTypes = require("./RateLimitTypes")

local function refill(bucket: RateLimitTypes.Bucket, now: number, rate: number, burst: number): RateLimitTypes.Bucket
    local elapsed = math.max(0, now - bucket.at)
    return { tokens = math.min(burst, bucket.tokens + elapsed * rate), at = now }
end

return refill
