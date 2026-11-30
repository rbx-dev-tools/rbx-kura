# Receipts

!!! warning "In progress"
    The receipts module is written and tested against a stand-in for the core; its wiring to the core is under way. This page describes it from the [design](../design.md#112-receipts-t5-t6), without promising exact signatures.

For any game that sells developer products. It keeps the promise of requirement T5: **a purchase is never lost and never granted twice.**

## What a game writes

The game binds each product to a grant, which is a [named operation](../concepts/operations.md), and hands the module's answer to `ProcessReceipt`:

```luau
local receipts = createReceipts(playerData, config)

receipts.handle(GEMS_100, grantGems, function(receiptInfo)
    return 100
end)

MarketplaceService.ProcessReceipt = function(receiptInfo)
    return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
end
```

`process` answers the name of the decision (`"PurchaseGranted"` or `"NotProcessedYet"`), since the library names no Roblox global.

## How it keeps the promise

- The purchase id and the grant are **one change of memory**, so they go out in the same write. The purchase id is the grant's `once` id.
- `PurchaseGranted` is answered only after that write answers `Saved`. Anything else answers `NotProcessedYet`, and Roblox asks again later, on this server or another.
- A purchase already in the receipts as last saved answers `PurchaseGranted` at once, without granting again.
- The shop is closed while value is [frozen](../concepts/freeze.md), when the `shop` switch is off and during a shutdown: the answer is `NotProcessedYet`.
- A save never removes a receipt the key holds: the stored receipts and those of memory are merged, keeping the most recent ones.

The purchase id kept in the profile is ProfileStore's pattern; answering only after an awaited save is Scribe's.

## What is planned

- A purchase for someone else, delivered through the [inbox](transfers.md).
- Refunds (T6): a refund webhook leaves a support order in the record, applied by the owner as a withdrawal operation.
