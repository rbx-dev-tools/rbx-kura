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

`handle` binds a product to an operation on the buyer. `handleWith(productId, grant)` takes a function of the game instead, for a purchase that is not one operation on the buyer; it returns whether it granted. **A grant never yields**: it must put the purchase in memory at once, because the purchase id is recorded right after it and the two must leave in one write. A grant that yields is stopped where it stands (its thread is closed, so what came after the yield never runs), one that raises is caught with its stack, and both answer `NotProcessedYet` with nothing recorded and a warning that names the grant.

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
