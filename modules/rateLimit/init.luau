-- The rateLimit module of Kura, a package of its own (docs/installation.md).
-- A per-player rate limit on the operations a game names (E6), on the public hooks alone.
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local RateLimit = require(ServerStorage.Packages.RateLimit)
--   local limit = RateLimit.create(store, { operations = { "Shop.buy" }, perMinute = 30 })
--
-- Every type of `RateLimitTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local RateLimitTypes = require("@self/RateLimitTypes")
local createRateLimit = require("@self/createRateLimit")

export type Config = RateLimitTypes.Config
export type Bucket = RateLimitTypes.Bucket
export type RateLimit = RateLimitTypes.RateLimit

return table.freeze({
    -- A per-player rate limit on the operations a game names (E6), on the public hooks alone.
    create = createRateLimit,
})
