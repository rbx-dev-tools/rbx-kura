# Receipts

For any game that sells developer products. It keeps the promise of requirement T5: **a purchase is never lost and never granted twice.**

## What a game writes

A ModuleScript declares the products. Each is bound to a grant, and a grant is a [named operation](../concepts/operations.md):

<!-- example: modules/receipts -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

-- The ids of your developer products (made-up ids here).
local GEMS_100, GEMS_550, STARTER_PACK = 1234567890, 1234567891, 1234567892

return function(playerData: PlayerData.PlayerData)
    local receipts = PlayerData.createReceipts(playerData) -- before any player is loaded
    local gems = playerData.slice({ key = "gems", default = { amount = 0 } })
    gems.total("gems", function(data)
        return data.amount
    end)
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
    local perks = playerData.slice({ key = "perks", default = { starter = false } })
    local unlock = perks.operation({
        name = "Perks.starter",
        run = function(_data, _: nil)
            return { starter = true }, nil
        end,
    })
    receipts.handleWith(STARTER_PACK, function(receipt)
        return playerData.applyAll({
            playerData.step(receipt.PlayerId, unlock, nil),
            playerData.step(receipt.PlayerId, grantGems, 200),
        }).ok
    end)

    return { receipts = receipts, gems = gems, perks = perks }
end
```

One server Script wires it to the engine:

<!-- example: modules/receiptsServer -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local PlayerData = require(ServerStorage.PlayerData)
local declareShop = require(ServerStorage.Game.shop) -- the module above

local services = PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, warn = warn })
local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
local shop = declareShop(playerData) -- before any player is loaded
PlayerData.bindPlayers(playerData, services, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
    return Enum.ProductPurchaseDecision[shop.receipts.process(receiptInfo)]
end
```

## The calls

`createReceipts(playerData, config?)` registers the module, **before any player is loaded**. `config.kept` is how many purchase ids a record remembers (500 by default).

| Call | Yields | What it does |
|---|---|---|
| `handle(productId, operation, argsOf)` | no | Grants the product by applying `operation` to the buyer, with the arguments `argsOf(receipt)` returns. |
| `handleWith(productId, grant)` | no | Grants it with a function of yours, `grant(receipt)`, which returns whether it granted. For a purchase that is not one operation on the buyer. |
| `process(receipt)` | yes | What you give to `ProcessReceipt`. Answers the name of the decision, `"PurchaseGranted"` or `"NotProcessedYet"`, since the library names no Roblox global. |

A second handler for one product raises `receipts: the product 1234567890 already has a handler`.

## What is guaranteed

- The purchase id and the grant are **one change of memory**, so they go out in the same write.
- `PurchaseGranted` is answered only after that write answers `Saved`.
- A purchase already in the receipts as last saved answers `PurchaseGranted` at once, without granting again, on this server or any other.
- A save never removes a receipt the key holds: the stored receipts and those of memory are merged, keeping the most recent ones.
- No [`allow` hook](../concepts/writing-a-module.md) of your game is asked about a grant: the player has paid.

## When the answer is `NotProcessedYet`

Roblox asks again later, on this server or another. Each case is counted, through the `count` option of `createRobloxServices`.

| Case | Counter |
|---|---|
| The buyer has no session here, or [value cannot move](../concepts/moving-value.md) | `receipts.refused.notConfirmed` |
| The server is closing, or the [switch](audit-and-switches.md#switches) `shop` is off or unreadable | `receipts.refused.closed` |
| No handler for the product (a warning names it) | `receipts.refused.unknownProduct` |
| The grant refused or returned false | `receipts.refused.grant` |
| The grant raised or yielded (a warning holds its stack) | `receipts.grant.raised`, `receipts.grant.yielded`, and `receipts.refused.grant` |
| The write did not answer `Saved` | `receipts.refused.notSaved` |

A grant is answered `PurchaseGranted` under `receipts.granted`, or `receipts.replayed` for one already saved.

## Limits

- **A grant never yields.** It must put the whole purchase in memory at once, because the purchase id is recorded right after it. A grant that yields is stopped where it stands (what came after the yield never runs), one that raises is caught, and both answer `NotProcessedYet` with no purchase id recorded.
- **Make the grant one call**: one operation, or one `applyAll`. A function given to `handleWith` that applies an operation and then raises or yields leaves that operation in memory with no purchase id: the next attempt applies it again.
- **A grant that refuses for good is asked for ever.** An item already owned must still give something, or the player pays for nothing.
- The buyer must have a session on this server.
- A purchase for another player is not supported yet. Neither are refunds (T6) nor game passes (T7).

The purchase id kept in the profile is ProfileStore's pattern; answering only after an awaited save is Scribe's.
