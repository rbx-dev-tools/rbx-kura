# Receipts

For any game that sells developer products. Its promise: **a purchase is never lost and never granted twice.**

## The smallest shop

A whole server Script that sells 100 coins for Robux (install the package first, [below](#installing-it)):

<!-- example: modules/receiptsSmallest -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)
local Receipts = require(ServerStorage.Packages.Receipts)

local COINS_100 = 1234567890 -- the id of your developer product

local store = Kura.createStore({ storeName = "mygame" })
local receipts = Receipts.create(store) -- before any player is loaded

local coins = store.slice({ key = "coins", default = { balance = 0 } })
local addCoins = coins.operation({
    name = "Coins.add",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})

-- Buying the product runs `addCoins` on the buyer, with 100.
receipts.handle(COINS_100, addCoins, function(_receipt)
    return 100
end)

Kura.bindPlayers(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

-- Roblox calls this for every purchase, and again until it answers PurchaseGranted.
game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
    return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
        then Enum.ProductPurchaseDecision.PurchaseGranted
        else Enum.ProductPurchaseDecision.NotProcessedYet
end
```

### What it answers, what it stores

=== "Answer"

    ```lua
    -- The purchase "a1b2c3" of COINS_100:
    receipts.processAsync(receiptInfo) --> "PurchaseGranted", once the save with the coins and the id is done
    -- The same receipt again (Roblox asks again after a crash or a timeout):
    receipts.processAsync(receiptInfo) --> "PurchaseGranted", and grants nothing
    -- A buyer who is not on this server, or a product with no handler:
    receipts.processAsync(receiptInfo) --> "NotProcessedYet": Roblox asks again later
    ```

The buyer's record before and after, as JSON (the session fields of `meta` left out):

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 0 } }, "meta": {} }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 100 } }, "meta": { "receipts": { "a1b2c3": 1 } } }
    ```

`meta.receipts` holds the purchase ids already granted, each with its order of arrival (1, 2, 3...), the last 500 of them. The coins and the id are one change, saved in one write: there is never a moment where one is saved without the other.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Receipts = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/receipts" }
# Only for gifts bought for another player, below, with the inbox they are sent through.
Gifts = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/gifts" }
Inbox = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/inbox" }
```

and require it beside the core: `local Receipts = require(ServerStorage.Packages.Receipts)`.

## Several products, and a pack

A game with more products declares them in a ModuleScript. Each product is bound to a grant, and a grant is a [named operation](../concepts/operations.md). A pack that changes two slices is one `applyAll`:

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
        run = function(data, bought: number)
            data.amount += bought
            return data, data.amount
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
        run = function(data)
            data.starter = true
            return data, nil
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
Kura.bindPlayers(store, {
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

`Receipts.create(store, config?)` registers the module, **before any player is loaded**. `config.kept` is how many purchase ids a record remembers (500 by default). `config.retrySaves` (0 by default) is how many times the same call saves again, 10 seconds apart, when the save of a granted purchase fails, while this server holds the record and is not closing; 0 answers `NotProcessedYet` at once and leaves the retry to Roblox. A retry only saves: the grant is already in memory with its purchase id, so it never grants twice.

| Call | Yields | What it does |
|---|---|---|
| `handle(productId, operation, argsOf)` | no | Grants the product by applying `operation` to the buyer, with the arguments `argsOf(receipt)` returns. Returns the function that removes this handler. |
| `handleWith(productId, grant)` | no | Grants it with a function of yours, `grant(receipt)`, which returns whether it granted. For a purchase that is not one operation on the buyer. Returns the function that removes this handler. **It changes the records of this store only** (below). |
| `processAsync(receipt)` | yes | What you give to `ProcessReceipt`. Answers the name of the decision, `"PurchaseGranted"` or `"NotProcessedYet"`, since the library names no Roblox global. |
| `processBoundAsync(receipt)` | yes | What you give to the per-product handlers of `BindReceiptHandler`. Answers in the terms of `Enum.ReceiptDecision`, `"Processed"` or `"NotProcessedYet"`. |
| `products()` | no | The products that have a handler, for the filter of `BindReceiptHandler`. |

!!! warning "A grant changes the records of its own store, never those of another store"
    The purchase id is saved in the buyer's record, in the same write as what the grant changed,
    and that write belongs to the store `Receipts.create` was given. A grant that changed a record
    of another store (a world of your worlds store, a pet of a second store) would leave in a write
    of that other store: a server that crashes between the two saves loses the purchase, or grants
    it again on the next server. So the library refuses it: the other store raises
    `the instance "worlds" refuses a change made in a grant of another instance`, the grant changes
    nothing and the receipt answers `NotProcessedYet` until the game is fixed. Grant the purchase to
    the buyer's own record (a credit, a token), and let the game spend it from there.
    A thread the grant spawns escapes the check, and the guarantee with it: a grant never spawns.

`processAsync` and `processBoundAsync` read and write the same purchase ids, so a purchase delivered through one and then the other is granted once: a game can move from `ProcessReceipt` to bound handlers, or use both. Bind after every `handle`; without the filter, the handler catches every developer product no other handler claims.

<!-- example: modules/receiptsBound -->
```luau
MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receiptInfo)
    return if receipts.processBoundAsync(receiptInfo) == "Processed"
        then Enum.ReceiptDecision.Processed
        else Enum.ReceiptDecision.NotProcessedYet
end, receipts.products())
```

A product has one handler at a time. Binding it again replaces its handler, with the warning `receipts: the product 1234567890 had a handler, which this one replaces`, so a game that reads its product ids from place attributes binds again when they change. The function a binding returns removes that binding only: once another replaced it, it does nothing. A product with no handler is never granted: its receipt answers `NotProcessedYet`, and Roblox asks again until a handler exists. A purchase already granted still answers `PurchaseGranted` after its handler was removed or replaced, because the purchase ids are checked before any handler is looked up. After a change of the products, call `BindReceiptHandler` again with the new `products()`.

## Two stores on one server: one ProcessReceipt

**A server has one `ProcessReceipt`.** Assigning it again replaces the function before: a game whose players' script and pets' script each assign it keeps only the one that ran last, and the products of the other answer `NotProcessedYet` until the game hands them to their module (Roblox asks again; nothing is lost, nothing is granted). Make one function that hands each receipt to the module that sells its product, through `products()`:

<!-- example: modules/receiptsTwoStores -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)
local Receipts = require(ServerStorage.Packages.Receipts)

local COINS_100, PET_EGG = 1234567890, 1234567891 -- the ids of your developer products

-- Two stores: the players' coins, and their pets in a store of its own.
local players = Kura.createStore({ storeName = "players" })
local pets = Kura.createStore({ storeName = "pets" })
local playerReceipts = Receipts.create(players) -- before any player is loaded
local petReceipts = Receipts.create(pets)

local coins = players.slice({ key = "coins", default = { balance = 0 } })
local addCoins = coins.operation({
    name = "Coins.add",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})
playerReceipts.handle(COINS_100, addCoins, function(_receipt)
    return 100
end)

local eggs = pets.slice({ key = "eggs", default = { count = 0 } })
local addEgg = eggs.action({
    name = "Eggs.add",
    run = function(data)
        data.count += 1
        return data, nil
    end,
})
petReceipts.handle(PET_EGG, addEgg, function(_receipt)
    return nil
end)

local messages = {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
}
Kura.bindPlayers(players, messages)
Kura.bindPlayers(pets, messages)

-- A server has ONE ProcessReceipt: a second assignment replaces the first. So one function
-- hands each receipt to the module that sells its product.
game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
    local receipts = playerReceipts
    if table.find(petReceipts.products(), receiptInfo.ProductId) ~= nil then
        receipts = petReceipts
    end
    return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
        then Enum.ProductPurchaseDecision.PurchaseGranted
        else Enum.ProductPurchaseDecision.NotProcessedYet
end
```

A receipt handed to the wrong module is not granted, and the module warns `receipts: the product 1234567890 is handled by the receipts of the store "players", but the receipt reached those of the store "pets": a server has one ProcessReceipt...`. Per-product handlers (`BindReceiptHandler` with each module's `products()`) avoid the question: each module binds its own products.

## Gifts bought for another player

A receipt names the buyer and the product, never the friend the buyer chose. So the friend is saved in the buyer's record **before** the purchase prompt opens, and the receipt sends the gift through the [inbox](transfers.md). `Gifts.create(store, receipts, inbox)` packages that:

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
        data.count += gift.amount
        return data, nil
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

### What it answers, what it stores

=== "Answer"

    ```lua
    gifts.prepareAsync(1234567890, 1234567891, GEMS_GIFT) --> { ok = true }, before the prompt,
    -- once the friend is saved in the buyer's record
    -- For a buyer with no session here: nothing saved, no prompt.
    gifts.prepareAsync(1234567890, 1234567891, GEMS_GIFT) --> { ok = false, reason = "NotLoaded" }
    -- The gift's purchase "p1":
    receipts.processAsync(receiptInfo) --> "PurchaseGranted" once the id and the gift on its way are saved
    ```

The buyer's record after `prepareAsync`, then after the purchase (the friend, `1234567891`, gets the gems now if online, or at their next load):

=== "Stored before"

    ```json
    { "data": { "gems": { "count": 0 } }, "meta": { "giftIntents": { "1234567890": { "to": 1234567891 } } } }
    ```

=== "Stored after"

    ```json
    {
      "data": { "gems": { "count": 0 } },
      "meta": {
        "giftIntents": {},
        "receipts": { "p1": 1 },
        "sent": { "player/u1234567891": 1800000000001 }
      }
    }
    ```

`meta.giftIntents` holds, per gift product, the friend chosen for the next purchase; `meta.sent` is the inbox's count of what this record sent to each other one ([Transfers](transfers.md) shows the friend's side).

| Call | Yields | What it does |
|---|---|---|
| `product(productId, transfer, argsOf)` | no | Sells the product as a gift: its receipt sends `transfer` from the buyer to the friend they chose, with the arguments `argsOf(receipt, receiverId)` returns. Binds the product in the receipts module and returns the function that removes it. |
| `prepareAsync(giverId, receiverId, productId)` | yes | Keeps the friend for the next purchase of the product in the buyer's record and saves it. Prompt only when it answers ok. It refuses, changing nothing, with `NotLoaded`, `SameRecord`, `NoTarget`, `NotConfirmed` or the reason of your `allow` hook, asked about the debit of the product's transfer with no arguments; the save answers `SaveFailed` (also when the limit of forced saves refused it), `SaveUnknown` or `NotOwned`. A newer choice for the same product replaces the older. |
| `intended(giverId, productId)` | no | The friend chosen for the product and not yet sent, or nil. |

A receipt with no friend chosen grants nothing and answers `NotProcessedYet` (counted as `gifts.refused.noIntent`): a gift never goes to the buyer instead. A receipt still waiting when the buyer prepares another gift of the same product goes to the newer friend.

## What is guaranteed

- The purchase id and the grant are **one change of memory**, so they go out in the same write.
- `PurchaseGranted` is answered only after that write answers `Saved`.
- A purchase already in the saved receipts answers `PurchaseGranted` at once, without granting again, on this server or any other.
- A save never removes a receipt the key holds: the stored receipts and those of memory are merged, keeping the most recent ones.
- A grant that changed the memory of the record (a slice, or a gift put in the outbox) and then raised, yielded or refused keeps its purchase id with that change, and the answer is `PurchaseGranted` once saved: the purchase is never granted a second time, even half done. It is counted as `receipts.partialGrant`, with a warning.
- No [`allow` hook](../concepts/operations.md) of your game is asked about a grant: the player has paid.

## When the answer is `NotProcessedYet`

Roblox asks again later, on this server or another. Each case is counted, through the `count` option of `createRobloxServices`.

| Case | Counter |
|---|---|
| The buyer has no session here, or [value cannot move](../concepts/moving-value.md) | `receipts.refused.notConfirmed` |
| No handler for the product (a warning names it) | `receipts.refused.unknownProduct` |
| The grant refused, returned false, raised or yielded before it changed anything (a warning holds the stack of a raise or a yield) | `receipts.refused.grant` |
| The write did not answer `Saved` | `receipts.refused.notSaved` |

A grant is answered `PurchaseGranted` under `receipts.granted`, or `receipts.replayed` for one already saved. Each save tried again by `retrySaves` counts `receipts.retried`.

## Limits

- **A grant never yields.** It must put the whole purchase in memory at once, because the purchase id is recorded right after it. A grant that yields is stopped where it stands: what came after the yield never runs.
- **Check before the first change.** A grant that fails after it changed the data keeps its purchase id (above), so what came after the failure is never granted. Make the grant one call (one operation, or one `applyAll`) and check everything it can refuse before its first change.
- **A grant that refuses for good is asked for ever.** An item already owned must still give something, or the player pays for nothing.
- The buyer must have a session on this server.
- Refunds go through [orders](orders.md#refunds).

The purchase id kept in the profile is ProfileStore's pattern; answering only after an awaited save is Scribe's.
