-- The knob of the servers' read cache: how long a cached value lives, drawn from the seed for each
-- value within a range a scenario may change. It starts at the range of DataStoreFormat, so the
-- cache is on unless a run turns it off with `lifetime.max = 0`. A scenario may give a data store
-- a range of its own (`stores`), wider than the real service's, to reach a path the measured
-- range seldom does.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")

local function createCacheControl(random: SimTypes.Prng): DataStoreTypes.CacheControl
    local lifetime = { min = DataStoreFormat.CACHE_SECONDS.min, max = DataStoreFormat.CACHE_SECONDS.max }
    local stores: { [string]: DataStoreTypes.Latency } = {}
    return {
        lifetime = lifetime,
        stores = stores,
        sampleLifetime = function(store: string): number
            local range = stores[store] or lifetime
            if range.max <= 0 then
                return 0
            end
            return random.range(math.min(range.min, range.max), range.max)
        end,
    }
end

return createCacheControl
