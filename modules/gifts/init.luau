-- The gifts module of Kura, a package of its own (docs/installation.md).
-- A developer product one player buys for another, sent through the inbox (A33).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Gifts = require(ServerStorage.Packages.Gifts)
--   local gifts = Gifts.create(store, receipts, inbox, { products = giftProducts })
--
-- Every type of `GiftTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local GiftTypes = require("@self/GiftTypes")
local createGifts = require("@self/createGifts")

export type Intent = GiftTypes.Intent
export type GiftProduct = GiftTypes.GiftProduct
export type Context = GiftTypes.Context
export type Gifts = GiftTypes.Gifts

return table.freeze({
    -- A developer product one player buys for another, sent through the inbox (A33).
    create = createGifts,
})
