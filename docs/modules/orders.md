# Orders: admin, support and refunds

For any game that runs support, event rewards, compensations, codes or refunds: something outside the player's session asks for a change of their record. The player may be on this server, on another one, or offline. The promises are T3 (**applied exactly once**), X4 (**support acts without conflict**) and T6 (**a refund applies once, and never to a purchase the record did not grant**).

An **order** is a request left in the player's record. Whoever holds the record applies it, once, by the operation it names. The caller needs no session and no lock: it never waits for the player, and never takes the record from the server they play on.

## What a tool writes

<!-- example: modules/supportTool -->
```luau
type Coins = { balance: number }

return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<Coins>)
    -- Takes back what a refunded pack gave, down to zero: the coins may be spent already.
    coins.operation({
        name = "Shop.refundPack",
        category = "Refund",
        run = function(data, amount: number)
            return { balance = math.max(data.balance - amount, 0) }, nil
        end,
    })
    local orders = PlayerData.createOrders(playerData) -- before the first load

    -- Each call yields, and answers a Result.
    local function refund(userId: number, purchaseId: string, coinsGiven: number)
        return orders.refund(userId, {
            purchase = purchaseId, -- the PurchaseId the receipts module granted
            operation = "Shop.refundPack",
            args = coinsGiven,
            by = "refunds",
        })
    end
    local function hold(userId: number, ticket: string, note: string)
        return orders.place(userId, { kind = "hold", by = "support", note = note }, ticket)
    end
    local function lift(userId: number, ticket: string)
        return orders.place(userId, { kind = "lift", by = "support" }, ticket)
    end
    -- What the key holds: what waits, what the owner refused and why, and the hold.
    local function review(userId: number): { string }
        local listed = orders.list(userId)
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

Every server that may hold a player's record must create the module, since the owner is who applies an order. A server that only sends orders creates it too.

## The three kinds

| Kind | What the owner does |
|---|---|
| `apply` | Runs the operation named by `operation` with `args`, on its own memory, all or nothing, like any operation. `applied` fires with `origin = "order"`. The game's `allow` hooks are not asked: support decided. |
| `hold` | Value stops moving out of the record: `canMoveValue` answers false and a move of value is refused with `OnHold`, until a `lift`. |
| `lift` | Ends the hold. |

**A hold blocks moves of value only.** The player keeps playing, earning and saving: a hold is for the time an investigation takes (a chargeback, a suspected duplication), and freezing every change would lose the progress of a player who may well be innocent, and the saves a renewal carries. What it stops is what could hide value from the investigation: gifts, trades, drops, spending. Support's own orders go through a hold, since support is who holds: a refund on a held record still lands.

## When an order is applied

- **The player is offline**: at their next load, before `loaded`. A player who never played gets a record that waits for them, held by nobody.
- **The player is on a server**: at that server's next save, within a save period (10 seconds); the write after it carries the change and removes the order.
- **A crash between the two**: the change was only in memory, and the order is still in the key. The next owner applies it, once.

The change and the removal of the order go out in the same write, with the order's id among the ids done. An id is never applied twice: the record keeps the last 500 ids done, the rule of the receipts.

## What the calls answer

`orders.place(id, request, orderId)` yields and answers a `Result`. The `orderId` is yours: a ticket number, an event and a user id, a code. **Send a retry with the same id**: if the first call landed, the retry answers `Duplicate`, which counts as placed.

| Reason | When |
|---|---|
| `Duplicate` | The id is in the record already, pending or done. |
| `TooMany` | 100 orders wait in the record, or 10 of the same sender (`by`). The owner applies them at its next save, or the player's next load. |
| `TooLarge` | The order takes over 2000 bytes. |
| `Invalid` | An empty id or sender, an `apply` with no operation, arguments a data store does not keep. |
| `Erased`, `Corrupt`, `NewerData` | The record cannot take an order. |
| `SaveFailed` | The write failed or could not be confirmed. Try again with the same id. |

The bounds are options of `createOrders(playerData, { maxPending, maxPerSender, maxBytes })`.

`orders.list(id)` reads the key itself, never the cache: the orders pending, the orders the owner refused with their reason, and the hold. An order the owner cannot apply (its operation is unknown to the build, returns nil or raises) is **refused**: kept with its reason for this list, and never tried again. One refused for a reason that passes (the lease is not confirmed, a transaction holds the slice) waits for the next save, and the orders after it wait too, so a hold and its lift keep their order.

## Refunds

A refund comes from the refund webhook, outside the game. The endpoint hands it to a tool that calls `orders.refund(id, { purchase, operation, args, by })`. The order's id is `refund/<purchase>`, so a refund delivered twice is one order. The owner first looks for the purchase id among the purchases the receipts module granted: a refund of a purchase the record never granted is refused with `NotGranted`, recorded and does nothing.
