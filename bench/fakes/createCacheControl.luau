-- The knob of the servers' read cache: how long a cached value lives, drawn from the seed for each
-- value within a range a scenario may change. It starts at the range of DataStoreFormat, so the
-- cache is on unless a run turns it off with `lifetime.max = 0`.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")

local function createCacheControl(random: SimTypes.Prng): DataStoreTypes.CacheControl
    local lifetime = { min = DataStoreFormat.CACHE_SECONDS.min, max = DataStoreFormat.CACHE_SECONDS.max }
    return {
        lifetime = lifetime,
        sampleLifetime = function(): number
            if lifetime.max <= 0 then
                return 0
            end
            return random.range(math.min(lifetime.min, lifetime.max), lifetime.max)
        end,
    }
end

return createCacheControl
