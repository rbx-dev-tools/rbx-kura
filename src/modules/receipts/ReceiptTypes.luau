-- Types of the receipts module (design 11.2, requirement T5).
local PluginTypes = require("../PluginTypes")

export type Id = PluginTypes.Id
export type Cleanup = () -> ()

-- The same shapes as `Result` and `Operation` of the core's public types.
export type Result<R> = { ok: true, value: R } | { ok: false, reason: string, detail: unknown? }
export type Operation<A, R> = { name: string, slice: string, sample: ((args: A) -> R)? }

-- What the module needs from the instance made by `createPlayerData`. Every member but `plug`
-- is a member of the core's `PlayerData`, with the same type. `plug` is missing from the core:
-- it registers a plug-in (design 11.1).
export type Host = {
    plug: (plugin: PluginTypes.Plugin) -> (),
    apply: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Result<R>,
    exitsOpen: (id: Id) -> boolean,
    -- Yields. Its outcome is the one of a save whose snapshot was taken after the call.
    saveAsync: (id: Id) -> PluginTypes.SaveOutcome,
    observe: (bind: (id: Id) -> Cleanup?) -> Cleanup,
}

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

-- Puts the purchase in the memory of the buyer's record, at once and without yielding. False
-- when it could not: the receipt is then not recorded, and the platform asks again.
export type Grant = (receipt: ReceiptInfo) -> boolean

export type Config = {
    -- Whether the shop is open: the switch `shop` of the switches module (X1). Open when absent.
    shopOpen: (() -> boolean)?,
    -- `report.warn` and `report.count` of the core's services.
    warn: ((message: string) -> ())?,
    count: ((name: string, amount: number) -> ())?,
    -- Purchase ids remembered per record; ReceiptFormat.RECEIPTS_KEPT when absent.
    kept: number?,
}

-- The receipts of one session of this server.
export type SessionState = {
    sessionId: string,
    -- Purchase id -> order of arrival, as memory has them: granted, saved or not.
    memory: { [string]: number },
    -- The purchase ids known to be in the key: seen there by a transform, or carried by a save
    -- this module asked for and that answered `Saved`.
    saved: { [string]: boolean },
    -- The order the next purchase takes.
    next: number,
}

-- What `processReceipt` works with: the state `createReceipts` holds.
export type Context = {
    host: Host,
    states: { [Id]: SessionState },
    grants: { [number]: Grant },
    shopOpen: () -> boolean,
    isClosing: () -> boolean,
    warn: (message: string) -> (),
    count: (name: string, amount: number) -> (),
    kept: number,
}

export type Receipts = {
    -- Binds a product to the operation that grants it to the buyer.
    handle: <A, R>(productId: number, operation: Operation<A, R>, argsOf: (receipt: ReceiptInfo) -> A) -> (),
    -- Binds a product to a grant the game writes itself: for someone else, or outside the profile.
    handleWith: (productId: number, grant: Grant) -> (),
    -- What the game gives to ProcessReceipt. Yields.
    process: (receipt: ReceiptInfo) -> Answer,
}

return nil
