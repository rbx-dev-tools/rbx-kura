# Orders: admin, support and refunds

For any game that runs support, event rewards, compensations, codes or refunds: something outside the player's session asks for a change of their record. The player may be on this server, on another one, or offline. Its promises: an order is **applied exactly once**, **support acts without conflicting with the game**, and **a refund applies once, and never to a purchase the player was not granted**.

## The smallest order

Support gives 100 coins to a player, wherever they are (install the package first, [below](#installing-it)). `store` is your store and `coins` a slice `{ balance: number }`:

<!-- example: modules/giveCoinsOrder -->
```luau
local orders = Orders.create(store) -- before any player is loaded, on every server

local giveCoins = coins.operation({
    name = "Coins.give",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})

-- From a support command, on any server. Yields. The player may be here, elsewhere, or offline.
local function compensate(userId: number, ticket: string): Kura.Result<nil>
    return orders.applyAsync(userId, ticket, giveCoins, 100, { by = "support", note = "lost coins" })
end
```

### What it answers, what it stores

=== "Answer"

    ```lua
    compensate(1234567890, "ticket-4521") --> { ok = true }: the order is in the player's record
    -- The same again (a retry after a timeout): already placed, which counts as done.
    compensate(1234567890, "ticket-4521") --> { ok = false, reason = "Duplicate", detail = "AlreadyThere" }
    ```

The player is offline. Their record right after the call, then after their next load:

=== "Stored before"

    ```json
    {
      "data": {},
      "meta": {
        "orders": {
          "ticket-4521": {
            "kind": "apply", "operation": "Coins.give", "args": 100,
            "by": "support", "note": "lost coins", "seq": 1
          }
        }
      }
    }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 100 } }, "meta": { "ordersDone": { "ticket-4521": 1 } } }
    ```

An **order** is a request left in the player's record (`meta.orders`). Whoever holds the record applies it, once, by the operation it names, and keeps its id in `meta.ordersDone` (the last 500), so the same id is never applied twice. The caller needs no session and no lock: it never waits for the player, and never takes the record from the server they play on.

## Installing it

The module is a package of its own ([Installation](../installation.md)). Add it to the `[dependencies]` of your `pesde.toml`, at the same tag as the core:

```toml
Orders = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/orders" }
```

and require it beside the core: `local Orders = require(ServerStorage.Packages.Orders)`.

Every server that may hold a player's record must create the module, since the owner is who applies an order. A server that only sends orders creates it too.

## A support tool: refunds, holds, review

A tool with more to do: take back what a refunded pack gave, hold a record during an investigation, and list what waits:

<!-- example: modules/supportTool -->
```luau
type Coins = { balance: number }

return function(store: Kura.Store, coins: Kura.Slice<Coins>)
    -- Takes back what a refunded pack gave, down to zero: the coins may be spent already.
    local refundPack = coins.operation({
        name = "Shop.refundPack",
        run = function(data, amount: number)
            data.balance = math.max(data.balance - amount, 0)
            return data, nil
        end,
    })
    local orders = Orders.create(store) -- before the first load

    -- Each call yields, and answers a Result.
    local function refund(userId: number, purchaseId: string, coinsGiven: number)
        -- `purchaseId`: the PurchaseId the receipts module granted. `args` is checked against the operation.
        return orders.refundAsync(userId, purchaseId, refundPack, coinsGiven, { by = "refunds" })
    end
    local function hold(userId: number, ticket: string, note: string)
        return orders.holdAsync(userId, ticket, { by = "support", note = note })
    end
    local function lift(userId: number, ticket: string)
        return orders.liftAsync(userId, ticket, { by = "support" })
    end
    -- What the key holds: what waits, what the owner refused and why, and the hold.
    local function review(userId: number): { string }
        local listed = orders.listAsync(userId)
        if not listed.ok then
            return { `unreadable: {listed.reason}` }
        end
        local lines: { string } = {}
        for id, order in listed.value.pending do
            table.insert(lines, `pending {id}: {order.kind} by {order.by}`)
        end
        for id, refused in listed.value.refused do
            table.insert(lines, `refused {id}: {refused.reason}`)
        end
        local held = listed.value.hold
        if held ~= nil then
            table.insert(lines, `held by {held.order}`)
        end
        table.sort(lines)
        return lines
    end
    return { refund = refund, hold = hold, lift = lift, review = review }
end
```

## The three kinds

| Call, kind | Yields | What the owner does |
|---|---|---|
| `orders.applyAsync(id, orderId, operation, args, from)`, `apply` | yes | Runs `operation` with `args`, on its own memory, all or nothing, like any operation. `applied` fires with `origin = "order"`. The game's `allow` hooks are not asked: support decided. |
| `orders.holdAsync(id, orderId, from)`, `hold` | yes | Value stops moving out of the record: `canMoveValue` answers false and a move of value is refused with `OnHold`, until a `lift`. |
| `orders.liftAsync(id, orderId, from)`, `lift` | yes | Ends the hold. |

`from` says who sends the order and why: `{ by = "support", note = "ticket 4521" }`. The quota of a sender counts on `by`. An order keeps the name of its operation, not the handle: the server that applies it finds the operation among those its build declares, so `args` must be a value a data store keeps. The arguments are checked against the operation's type where the call is written.

**A hold blocks moves of value only.** The player keeps playing, earning and saving: a hold is for the time an investigation takes (a chargeback, a suspected duplication), and freezing every change would lose the progress of a player who may well be innocent, and the saves a renewal carries. What it stops is what could hide value from the investigation: gifts, trades, drops, spending. Support's own orders go through a hold, since support is who holds: a refund on a held record still lands.

## When an order is applied

- **The player is offline**: at their next load, before `loaded`. A player who never played gets a record that waits for them, held by nobody.
- **The player is on a server**: at that server's next save, within a save period (10 seconds); the write after it carries the change and removes the order.
- **A crash between the two**: the change was only in memory, and the order is still in the key. The next owner applies it, once.

The change and the removal of the order go out in the same write, with the order's id added to `meta.ordersDone`.

## What the calls answer

Each call yields and answers a `Result`. The `orderId` is yours: a ticket number, an event and a user id, a code. **Send a retry with the same id**: if the first call landed, the retry answers `Duplicate`, which counts as placed.

| Reason | When |
|---|---|
| `Duplicate` | The id is in the record already, pending or done. |
| `TooMany` | 100 orders wait in the record, or 10 of the same sender (`by`). The owner applies them at its next save, or the player's next load. |
| `TooLarge` | The order takes over 500 bytes (`maxBytes`). |
| `Invalid` | An empty id or sender, an `apply` with no operation, arguments a data store does not keep. |
| `Erased`, `Corrupt`, `NewerData` | The record cannot take an order. |
| `SaveFailed` | The write failed or could not be confirmed. Try again with the same id. |

The bounds are options of `Orders.create(store, { maxPending, maxPerSender, maxBytes })`.

`orders.listAsync(id)` reads the key itself, never the cache: the orders pending, the orders the owner refused with their reason, and the hold. An order the owner cannot apply (its operation is unknown to the build, returns nil or raises) is **refused**: kept with its reason for this list, and never tried again. One refused for a reason that passes (value cannot move, a transaction holds the slice) waits for the next save, and the orders after it wait too, so a hold and its lift keep their order.

## Refunds

A refund comes from the refund webhook, outside the game. The endpoint hands it to a tool that calls `orders.refundAsync(id, purchase, operation, args, from)`, where `purchase` is the `PurchaseId` the webhook names. The order's id is `refund/<purchase>`, so a refund delivered twice is one order. The owner first looks for the purchase id among the purchases the receipts module granted: a refund of a purchase the record never granted is refused with `NotGranted`, recorded and does nothing.

The record after the support tool above held it (`hold(USER, "ticket-1", "chargeback")`) and sent a refund of a purchase it never granted (`refund(USER, "purchase-1", 100)`), once its owner applied both:

```json
{
  "data": { "coins": { "balance": 0 } },
  "meta": {
    "hold": { "order": "ticket-1", "by": "support", "note": "chargeback" },
    "ordersDone": { "ticket-1": 1, "refund/purchase-1": 2 },
    "ordersRefused": {
      "refund/purchase-1": {
        "kind": "apply", "operation": "Shop.refundPack", "by": "refunds",
        "reason": "NotGranted", "number": 2, "at": 1800000000
      }
    }
  }
}
```

`meta.hold` stays until a `lift`; `meta.ordersRefused` keeps the last 50 refusals for `listAsync`.

## Placing an order from outside the game

A tool with no Roblox server (a support bot, a small web service, the endpoint of the refund webhook) places the same order through the data store API of Open Cloud. The tool lives in `tools/orders` of this repository and runs in [Lune](https://lune-org.github.io/docs), not in Roblox: a game copies nothing of it into a place.

```sh
export ROBLOX_API_KEY=...   # read, create and update on the universe's data stores
lune run order -- <universeId> <store> <userId> <operation> <argsJson> <orderId>
lune run order -- 1234567890 mygame.players.production.v1 1234567890 Admin.giveCoins 100 ticket-4521
lune run order -- 1234567890 mygame.players.production.v1 1234567890 hold null ticket-4522 --note chargeback
```

`<store>` is the store of the player's records, as the game's naming names it (`<storeName>`); the key is `u<userId>`, or the one `--key` gives (a world). `<operation>` is the name of a declared operation, or `hold` or `lift` with `null` arguments. `--by <sender>` sets the sender the quotas count (`support` by default), `--note <text>` the note. The key may also come from `--api-key`; it is sent in a request header and never printed. The command exits with 0 when the order is in the record (placed, or `Duplicate`: already there), 1 when it was refused or failed (run it again with the same order id), 2 when the command cannot be read.

A game's own Lune tool calls the functions behind it: `placeCloudOrderAsync(call, request, orderId)` and `refundCloudOrderAsync(call, refund)` (`tools/orders`), where `call` holds the transport (`liveTransport()` of `bench/cloud`), the API key, the target (`universeId`, `store`, `key`) and, when the game changed them, the limits given to `createOrders`.

**The record is the one a server would have written.** The tool runs the transform the calls of a server run, `orderTransform`, on the value it reads, and answers with the same reasons. What changes is the write: Open Cloud has no `UpdateAsync`, so the tool reads the entry with its etag, runs the transform, and writes back only if the entry is still the one it read (an update conditioned on the etag, or a creation that fails when the key exists). Never a blind set. When a server saved the record in between, the write is refused and the tool reads again, up to 5 times. The user ids and attributes of the key are sent back with the value, since an update clears those it does not carry. A record that cannot be read (`Corrupt`, `NewerData`) or is erased is never written. Its writes are never an owner's (`meta.written.owner` false), so the stamp of an order never passes for the player's last visit.

Every request of the tool is taken from the budget the game's servers share with Open Cloud (requirements, section 0): an order is two to four requests.

## How it is proved

- Specs next to each file of `modules/orders` and `tools/orders`, and the fixture of this page, run against the memory world.
- The bench scenarios `ordersWhilePlaying` and `refund` (`lune run bench -- sweep --scenario ordersWhilePlaying --adapter kura`): orders placed from a server and over Open Cloud on the simulated service while the player plays, moves and their server crashes, with one write in twelve landing and then raising; an order for a player who never played; a hold and its lift; a refund delivered twice. The checks: each order credited exactly once at rest, nothing leaves a player whose stored data is on hold, and a refund takes back once. 10 seeds each, no violation.
