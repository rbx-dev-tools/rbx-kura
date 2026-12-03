-- Types of the receipts module (design 11.2, requirement T5).
local Kura = require("./roblox_packages/Kura")

export type Id = Kura.Id

-- The table the platform hands to ProcessReceipt, as much of it as the module reads.
export type ReceiptInfo = {
    PurchaseId: string,
    PlayerId: number,
    ProductId: number,
    PlaceIdWherePurchased: number?,
    CurrencySpent: number?,
}

-- The name of the item of Enum.ProductPurchaseDecision to answer with.
export type Answer = "PurchaseGranted" | "NotProcessedYet"

-- The name of the item of Enum.ReceiptDecision a handler bound with `BindReceiptHandler` answers
-- with (section 0 of the requirements).
export type Decision = "Processed" | "NotProcessedYet"

-- Puts the purchase in the memory of the buyer's record, at once and without yielding. False
-- when it could not. A grant that answers false, raises or yields before it changed anything has
-- its receipt not recorded, and the platform asks again. One that changed the memory first (a
-- slice, or a zone such as a gift in the outbox) has its purchase id kept with that change: the
-- purchase is acknowledged once saved, and never granted again, so a grant that can fail half way
-- must undo nothing and check everything before its first change.
export type Grant = (receipt: ReceiptInfo) -> boolean

export type Config = {
    -- Purchase ids remembered per record; ReceiptFormat.RECEIPTS_KEPT when absent.
    kept: number?,
    -- How many times a purchase granted in memory whose save failed is saved again inside the
    -- same call, `ReceiptFormat.RETRY_SECONDS` apart, while this server holds the record. 0 by
    -- default: the answer is then `NotProcessedYet` at once and the platform asks again later.
    retrySaves: number?,
}

-- What the module keeps for one session of this server, beside the zone `receipts` of that
-- session, which holds the purchase ids as memory has them: granted, saved or not.
export type SessionState = {
    -- The purchase ids known to be in the key: seen there by the load, or carried by a write of
    -- this session that answered `Saved`.
    saved: { [string]: boolean },
    -- The order the next purchase takes.
    next: number,
}

-- What `processReceipt` works with: the state `createReceipts` holds.
export type Context = {
    host: Kura.Host,
    -- The store the module was made on: what a warning names (`warnMisrouted`).
    store: Kura.Store,
    -- By session id.
    states: { [string]: SessionState },
    grants: { [number]: Grant },
    kept: number,
    retrySaves: number,
}

export type Receipts = {
    -- Binds a product to the operation that grants it to the buyer. A product bound already is
    -- bound again, with a warning. Returns the function that removes this binding, which does
    -- nothing once another replaced it (design 31.5).
    handle: <A, R>(
        productId: number,
        operation: Kura.Operation<A, R>,
        argsOf: (receipt: ReceiptInfo) -> A
    ) -> () -> (),
    -- Binds a product to a grant the game writes itself: for someone else, or outside the profile.
    -- Replaces and removes as `handle` does. The grant changes records of this store only: a change
    -- of another instance is refused (it raises there, the grant changes nothing, NotProcessedYet),
    -- since its save could not carry the purchase id (`refuseForeignChange` in the core).
    handleWith: (productId: number, grant: Grant) -> () -> (),
    -- What the game gives to ProcessReceipt. Yields.
    processAsync: (receipt: ReceiptInfo) -> Answer,
    -- What the game gives to `BindReceiptHandler` for developer products. Yields. The same
    -- handling as `processAsync`, over the same received ids of the record: a purchase delivered
    -- through both entry points is granted once.
    processBoundAsync: (receipt: ReceiptInfo) -> Decision,
    -- The products that have a handler, for the filter of `BindReceiptHandler`.
    products: () -> { number },
}

return nil
