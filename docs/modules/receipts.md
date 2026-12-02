# Receipts

For any game that sells developer products. Its promise: **a purchase is never lost and never granted twice.**

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Receipts = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/receipts" }
# Only for gifts bought for another player, below, with the inbox they are sent through.
Gifts = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/gifts" }
Inbox = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/inbox" }
```

and require it beside the core: `local Receipts = require(ServerStorage.Packages.Receipts)`.

## What a game writes

A ModuleScript declares the products. Each is bound to a grant, and a grant is a [named operation](../concepts/operations.md):

<!-- example: modules/receipts -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Receipts = require(game:GetService("ServerStorage").Packages.Receipts)

type Gems = { amount: number }

-- The ids of your developer products (made-up ids here).
local GEMS_100, GEMS_550, STARTER_PACK = 1234567890, 1234567891, 1234567892

return function(store: Kura.Store)
    local receipts = Receipts.create(store) -- before any player is loaded
    local gems = store.slice<<Gems>>({
        key = "gems",
        default = { amount = 0 },
        valuables = {
            gems = function(data)
                return data.amount
            end,
        },
    })
    local grantGems = gems.operation({
        name = "Gems.purchase",
        category = "IAP",
        run = function(data, bought: number)
            return { amount = data.amount + bought }, data.amount + bought
        end,
    })

    -- A product is bound to an operation on the buyer. The third argument builds the arguments of
    -- that operation from the receipt.
    receipts.handle(GEMS_100, grantGems, function(_receipt)
        return 100
    end)
    receipts.handle(GEMS_550, grantGems, function(_receipt)
        return 550
    end)

    -- A product that changes two slices: one `applyAll`, so one change of memory. A grant never
    -- refuses for good: this one gives the gems again to a player who owns the perk already.
    local perks = store.slice({ key = "perks", default = { starter = false } })
    local unlock = perks.action({
        name = "Perks.starter",
        run = function(_data)
            return { starter = true }, nil
        end,
    })
    receipts.handleWith(STARTER_PACK, function(receipt)
        return store.applyAll({
            store.step(receipt.PlayerId, unlock),
            store.step(receipt.PlayerId, grantGems, 200),
        }).ok
    end)

    return { receipts = receipts, gems = gems, perks = perks }
end
```

One server Script wires it to the engine:

<!-- example: modules/receiptsServer -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)
local declareShop = require(ServerStorage.Game.shop) -- the module above

local store = Kura.createStore({ storeName = "mygame" })
local shop = declareShop(store) -- before any player is loaded
Kura.bindPlayersAsync(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
    return if shop.receipts.processAsync(receiptInfo) == "PurchaseGranted"
        then Enum.ProductPurchaseDecision.PurchaseGranted
        else Enum.ProductPurchaseDecision.NotProcessedYet
end
```

## The calls

`Receipts.create(store, config?)` registers the module, **before any player is loaded**. `config.kept` is how many purchase ids a record remembers (500 by default). `config.retrySaves` (0 by default) is how many times the same call saves again, 10 seconds apart, when the save of a granted purchase fails, while this server holds the record and is not closing; 0 answers `NotProcessedYet` at once and leaves the retry to the platform. A retry only saves: the grant is already in memory with its purchase id, so it never grants twice.

| Call | Yields | What it does |
|---|---|---|
| `handle(productId, operation, argsOf)` | no | Grants the product by applying `operation` to the buyer, with the arguments `argsOf(receipt)` returns. Returns the function that removes this handler. |
| `handleWith(productId, grant)` | no | Grants it with a function of yours, `grant(receipt)`, which returns whether it granted. For a purchase that is not one operation on the buyer. Returns the function that removes this handler. |
| `processAsync(receipt)` | yes | What you give to `ProcessReceipt`. Answers the name of the decision, `"PurchaseGranted"` or `"NotProcessedYet"`, since the library names no Roblox global. |
| `processBoundAsync(receipt)` | yes | What you give to the per-product handlers of `BindReceiptHandler`. Answers in the terms of `Enum.ReceiptDecision`, `"Processed"` or `"NotProcessedYet"`. |
| `products()` | no | The products that have a handler, for the filter of `BindReceiptHandler`. |

`processAsync` and `processBoundAsync` read and write the same purchase ids of the record, so a purchase delivered through one and then the other is granted once: a game can move from `ProcessReceipt` to bound handlers, or use both. Bind after every `handle`; without the filter, the handler catches every developer product no other handler claims.

<!-- example: modules/receiptsBound -->
```luau
MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receiptInfo)
    return if receipts.processBoundAsync(receiptInfo) == "Processed"
        then Enum.ReceiptDecision.Processed
        else Enum.ReceiptDecision.NotProcessedYet
end, receipts.products())
```

A gift bought for someone else is a `handleWith` grant that calls `inbox.send` of the inbox module (see [transfers](transfers.md)) with an empty debit. `send` asks a save at once; that save waits until the purchase id is in memory too, so the gift and its purchase id always leave in the same write.

A product has one handler at a time. Binding it again replaces its handler, with the warning `receipts: the product 1234567890 had a handler, which this one replaces`, so a game that reads its product ids from place attributes binds again when they change. The function a binding returns removes that binding only: once another replaced it, it does nothing. A product with no handler is never granted: its receipt answers `NotProcessedYet`, and the platform asks again until a handler exists. A purchase already granted still answers `PurchaseGranted` after its handler was removed or replaced, because the purchase ids are checked before any handler is looked up. After a change of the products, call `BindReceiptHandler` again with the new `products()`.

## Gifts bought for another player

`Gifts.create(store, receipts, inbox)` packages that grant. The receipt names the buyer and the product, never the player the buyer chose, so the receiver is saved in the giver's record **before** the purchase prompt opens:

<!-- example: modules/giftProducts -->
```luau
type Gems = { count: number }
-- `prompt(userId, productId)` opens `MarketplaceService:PromptProductPurchase` for that player.
local GEMS_GIFT = 1234567890 -- a developer product of your game

local inbox = Inbox.create(store)
local gifts = Gifts.create(store, receipts, inbox)
local gems = store.slice<<Gems>>({ key = "gems", default = { count = 0 } })
-- The giver paid Robux: the debit moves nothing.
local give = gems.operation({
    name = "Gems.give",
    run = function(data, _gift: { amount: number })
        return data, nil
    end,
})
local receive = gems.operation({
    name = "Gems.receive",
    run = function(data, gift: { amount: number })
        return { count = data.count + gift.amount }, nil
    end,
})
local gemsGift = inbox.transfer({ name = "Gems.gift", debit = give, credit = receive })
gifts.product(GEMS_GIFT, gemsGift, function(_receipt, _receiverId)
    return { amount = 100 }
end)

-- On the giver's request, from a RemoteEvent: the receiver is saved, then the prompt opens.
local function promptGift(giverId: number, receiverId: number): Kura.Result<nil>
    local ready = gifts.prepareAsync(giverId, receiverId, GEMS_GIFT)
    if ready.ok then
        prompt(giverId, GEMS_GIFT)
    end
    return ready
end
```

| Call | Yields | What it does |
|---|---|---|
| `product(productId, transfer, argsOf)` | no | Sells the product as a gift: its receipt sends `transfer` from the buyer to the receiver they chose, with the arguments `argsOf(receipt, receiverId)` returns. Binds the product in the receipts module and returns the function that removes it. |
| `prepareAsync(giverId, receiverId, productId)` | yes | Keeps the receiver of the next purchase of the product in the giver's record and saves it. Prompt only when it answers ok. It refuses, changing nothing, with `NotLoaded`, `SameRecord`, `NoTarget`, `NotConfirmed` or the reason of a closed switch of the transfer's channel; the save answers `SaveFailed` (also when the limit of forced saves refused it), `SaveUnknown` or `NotOwned`. A newer intent for the same product replaces the older. |
| `intended(giverId, productId)` | no | The receiver chosen for the product and not yet sent, or nil. |

The giver's purchase is granted once by its purchase id, and the receiver is credited once by the inbox: online here, on another server, or at their next load. A receipt with no receiver chosen grants nothing and answers `NotProcessedYet` (counted as `gifts.refused.noIntent`): a gift never goes to the buyer instead. A receipt still waiting when the giver prepares another gift of the same product goes to the newer receiver.

## What is guaranteed

- The purchase id and the grant are **one change of memory**, so they go out in the same write.
- `PurchaseGranted` is answered only after that write answers `Saved`.
- A purchase already in the receipts as last saved answers `PurchaseGranted` at once, without granting again, on this server or any other.
- A save never removes a receipt the key holds: the stored receipts and those of memory are merged, keeping the most recent ones.
- A grant that changed the memory of the record (a slice, or a gift put in the outbox) and then raised, yielded or refused keeps its purchase id with that change, and the answer is `PurchaseGranted` once saved: the purchase is never granted a second time, even half done. It is counted as `receipts.partialGrant`, with a warning.
- No [`allow` hook](../guides/writing-a-plugin.md) of your game is asked about a grant: the player has paid.

## When the answer is `NotProcessedYet`

Roblox asks again later, on this server or another. Each case is counted, through the `count` option of `createRobloxServices`.

| Case | Counter |
|---|---|
| The buyer has no session here, or [value cannot move](../concepts/moving-value.md) | `receipts.refused.notConfirmed` |
| The server is closing, or the [switch](audit-and-switches.md#switches) `shop` is off or unreadable | `receipts.refused.closed` |
| No handler for the product (a warning names it) | `receipts.refused.unknownProduct` |
| The grant refused, returned false, raised or yielded before it changed anything (a warning holds the stack of a raise or a yield) | `receipts.refused.grant` |
| The write did not answer `Saved` | `receipts.refused.notSaved` |

A grant is answered `PurchaseGranted` under `receipts.granted`, or `receipts.replayed` for one already saved. Each save tried again by `retrySaves` counts `receipts.retried`.

## Limits

- **A grant never yields.** It must put the whole purchase in memory at once, because the purchase id is recorded right after it. A grant that yields is stopped where it stands: what came after the yield never runs.
- **Check before the first change.** A grant that fails after it changed the data keeps its purchase id (above), so what came after the failure is never granted. Make the grant one call (one operation, or one `applyAll`) and check everything it can refuse before its first change.
- **A grant that refuses for good is asked for ever.** An item already owned must still give something, or the player pays for nothing.
- The buyer must have a session on this server.
- Refunds are not supported. Game passes have [their own module](game-passes.md).

The purchase id kept in the profile is ProfileStore's pattern; answering only after an awaited save is Scribe's.
