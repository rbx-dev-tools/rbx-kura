-- Types of the gifts module (design 32.6, requirement A33): a developer product one player buys
-- for another, over the receipts and the transfers modules.
local InboxTypes = require("../inbox/InboxTypes")
local KuraTypes = require("../../KuraTypes")
local ReceiptTypes = require("../receipts/ReceiptTypes")

-- The receiver a giver chose for one product, as the zone `giftIntents` stores it.
export type Intent = { to: KuraTypes.Id }

-- A product sold as a gift: what the receiver is sent through the inbox.
export type GiftProduct = {
    transfer: InboxTypes.Transfer,
    -- The arguments of the transfer's operations, from the receipt and the receiver.
    argsOf: (receipt: ReceiptTypes.ReceiptInfo, receiverId: KuraTypes.Id) -> unknown,
}

-- What `prepareGift` and `grantGift` work with: the state `createGifts` holds.
export type Context = {
    host: KuraTypes.Host,
    store: KuraTypes.Store,
    inbox: InboxTypes.Inbox,
    products: { [number]: GiftProduct },
}

export type Gifts = {
    -- Sells a product as a gift: its receipt sends `transfer` from the buyer to the receiver the
    -- buyer chose with `prepareAsync`, with the arguments `argsOf` builds. The transfer's debit
    -- moves nothing, since the buyer paid Robux. Binds the product in the receipts module and
    -- returns the function that removes that binding (design 31.5).
    product: (
        productId: number,
        transfer: InboxTypes.Transfer,
        argsOf: (receipt: ReceiptTypes.ReceiptInfo, receiverId: KuraTypes.Id) -> unknown
    ) -> () -> (),
    -- Yields. Keeps in the giver's record the receiver of the next purchase of the product, and
    -- saves it: prompt the purchase only once this answers ok. A new intent for the same product
    -- replaces the one before.
    prepareAsync: (
        giverId: KuraTypes.Id,
        receiverId: KuraTypes.Id,
        productId: number
    ) -> KuraTypes.Result<nil>,
    -- The receiver the giver chose for the product and whose purchase has not arrived yet, or nil.
    intended: (giverId: KuraTypes.Id, productId: number) -> KuraTypes.Id?,
}

return nil
