-- The world's side of a purchase that acts on a world, declared on the instance of the worlds: an
-- effect for the whole world, one level per voucher applied.
--
--   Boost.add    one more level, and the purchase counted. Never refuses a purchase seen before:
--                a second application must show in the keys, not hide behind a refusal.
--   Boost.adopt  sets the slice to a whole value: what the naive transaction writes with.
local ShopTypes = require("./ShopTypes")
local TransferTypes = require("../transfers/TransferTypes")
local shaped = require("../transfers/shaped")

local DEFAULT: ShopTypes.Boosts = { level = 0, times = {}, by = {} }
local BOOST: ShopTypes.BoostArgs = { id = "", by = "" }

local function add(data: unknown, args: unknown): (unknown, unknown)
    local boosts, given = shaped(DEFAULT, data), shaped(BOOST, args)
    local times, by = table.clone(boosts.times), table.clone(boosts.by)
    times[given.id] = (times[given.id] or 0) + 1
    by[given.id] = given.by
    return { level = boosts.level + 1, times = times, by = by }, nil
end

local function adopt(_: unknown, args: unknown): (unknown, unknown)
    return args, nil
end

local function declareBoosts(core: TransferTypes.Core)
    core.slice({ key = "boosts", default = DEFAULT })
    core.operation({ name = "Boost.add", slice = "boosts", run = add })
    core.operation({ name = "Boost.adopt", slice = "boosts", run = adopt })
end

return declareBoosts
