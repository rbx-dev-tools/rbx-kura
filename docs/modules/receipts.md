# Receipts

For any game that sells developer products. It keeps the promise of requirement T5: **a purchase is never lost and never granted twice.**

## What a game writes

The game binds each product to a grant, which is a [named operation](../concepts/operations.md), and hands the module's answer to `ProcessReceipt`:

```luau
local receipts = PlayerData.createReceipts(playerData)

receipts.handle(GEMS_100, grantGems, function(receiptInfo)
    return 100
end)

MarketplaceService.ProcessReceipt = function(receiptInfo)
    return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
end
```

`process` answers the name of the decision (`"PurchaseGranted"` or `"NotProcessedYet"`), since the library names no Roblox global.

`handle` binds a product to an operation on the buyer. `handleWith(productId, grant)` takes a function of the game instead, for a purchase that is not one operation on the buyer; it returns whether it granted. **A grant never yields**: it must put the purchase in memory at once, because the purchase id is recorded right after it and the two must leave in one write. A grant that yields is stopped where it stands (its thread is closed, so what came after the yield never runs), and one that raises is caught with its stack; either is reported with a warning that names the grant. What follows depends on what the grant did first. If it changed nothing (or returned `false` before any change), the answer is `NotProcessedYet` with nothing recorded, and Roblox asks again. If it had already changed the memory of the record (a slice, or a gift put in the outbox by `inbox.send`), its purchase id is kept with that change and the answer is `PurchaseGranted` once saved: the purchase is never granted a second time, even half done. So a grant checks everything it can refuse before its first change.

A gift bought for someone else is a `handleWith` grant that calls `inbox.send` with an empty debit. `send` asks a save at once; that save waits until the purchase id is in memory too, so the gift and its purchase id always leave in the same write.

A game that uses the per-product handlers of `BindReceiptHandler` instead gives them `processBound`, which answers in the terms of `Enum.ReceiptDecision` (`"Processed"` or `"NotProcessedYet"`). Both entry points read and write the same received purchase ids of the record, so a purchase delivered through one and then the other is granted once, and a game can move from `ProcessReceipt` to bound handlers, or use both, without a double grant:

```luau
MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receiptInfo)
    return Enum.ReceiptDecision[receipts.processBound(receiptInfo)]
end, receipts.products())
```

`receipts.products()` lists the products that have a handler, for the filter; bind after every `handle`. Without the filter, the handler catches every developer product no other handler claims.

| Option | Default | What it does |
|---|---|---|
| `kept` | 500 | purchase ids remembered per record |
| `retrySaves` | 0 | when the save of a granted purchase fails, how many times the same call saves again, 10 seconds apart, while this server holds the record and is not closing. 0 answers `NotProcessedYet` at once and leaves the retry to the platform. A retry only saves: the grant is already in memory with its purchase id, so it can never grant twice. |

## How it keeps the promise

- The purchase id and the grant are **one change of memory**, so they go out in the same write. The purchase id is the grant's `once` id.
- `PurchaseGranted` is answered only after that write answers `Saved`. Anything else answers `NotProcessedYet`, and Roblox asks again later, on this server or another.
- A purchase already in the receipts as last saved answers `PurchaseGranted` at once, without granting again.
- The shop is closed while value [cannot move](../concepts/moving-value.md), when the `shop` switch is off and during a shutdown: the answer is `NotProcessedYet`.
- A save never removes a receipt the key holds: the stored receipts and those of memory are merged, keeping the most recent ones.

The purchase id kept in the profile is ProfileStore's pattern; answering only after an awaited save is Scribe's.

## What is planned

- A purchase for someone else, delivered through the [inbox](transfers.md).
- Refunds (T6): a refund webhook leaves a support order in the record, applied by the owner as a withdrawal operation.
