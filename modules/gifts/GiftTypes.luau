-- Types of the gifts module (design 32.6, requirement A33): a developer product one player buys
-- for another, over the receipts and the transfers modules.
local Inbox = require("./roblox_packages/Inbox")
local Kura = require("./roblox_packages/Kura")
local Receipts = require("./roblox_packages/Receipts")

-- The receiver a giver chose for one product, as the zone `giftIntents` stores it.
export type Intent = { to: Kura.Id }

-- A product sold as a gift: what the receiver is sent through the inbox.
export type GiftProduct = {
    transfer: Inbox.Transfer,
    -- The arguments of the transfer's operations, from the receipt and the receiver.
    argsOf: (receipt: Receipts.ReceiptInfo, receiverId: Kura.Id) -> unknown,
}

-- What `prepareGift` and `grantGift` work with: the state `createGifts` holds.
export type Context = {
    host: Kura.Host,
    store: Kura.Store,
    inbox: Inbox.Inbox,
    products: { [number]: GiftProduct },
}

export type Gifts = {
    -- Sells a product as a gift: its receipt sends `transfer` from the buyer to the receiver the
    -- buyer chose with `prepareAsync`, with the arguments `argsOf` builds. The transfer's debit
    -- moves nothing, since the buyer paid Robux. Binds the product in the receipts module and
    -- returns the function that removes that binding (design 31.5).
    product: (
        productId: number,
        transfer: Inbox.Transfer,
        argsOf: (receipt: Receipts.ReceiptInfo, receiverId: Kura.Id) -> unknown
    ) -> () -> (),
    -- Yields. Keeps in the giver's record the receiver of the next purchase of the product, and
    -- saves it: prompt the purchase only once this answers ok. A new intent for the same product
    -- replaces the one before.
    prepareAsync: (
        giverId: Kura.Id,
        receiverId: Kura.Id,
        productId: number
    ) -> Kura.Result<nil>,
    -- The receiver the giver chose for the product and whose purchase has not arrived yet, or nil.
    intended: (giverId: Kura.Id, productId: number) -> Kura.Id?,
}

return nil
