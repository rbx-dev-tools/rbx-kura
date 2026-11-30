# Transfers and dropped items

!!! warning "In progress"
    The inbox and drops modules are written, tested and swept on a stand-in for the core; their wiring to the core is under way. This page describes them from the [design](../design.md#113-inbox-and-transfers-t1-t3-t4) and from [Transfers, proof](../transfers.md), without promising exact signatures.

For games where value passes from one player or key to another: gifts, messages, items dropped for someone else to pick up, deposits into a world record. The promises are T1 (**the debit is durable before the credit**), T3 (**delivered exactly once**) and I1 (**a unique item is in one place**).

## A gift

A transfer pairs a debit operation on the sender with a credit operation on the receiver:

```luau
local inbox = createInbox(playerData)
local giftCoins = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })

-- The debit is in memory at once; the delivery is observable.
local gift = inbox.send(fromUserId, toUserId, giftCoins, { amount = 50 })
gift.settled(function(result)
    -- { ok = true } once the gift is durably in the receiver's record, on any server or offline
end)
```

The receiver may be on this server, on another, or offline: the credit is applied by whichever server next holds their record.

## How it keeps the promises

1. The debit and an outgoing entry go into the sender's record in **one write**. Nothing leaves before that write is `Saved`.
2. The entry is deposited in the receiver's inbox, strictly in order for each pair of players: an entry is sent only once every earlier one is confirmed delivered.
3. The receiver's owner applies the credit, marks the entry applied and removes it from the inbox, all in one write. A late copy of the deposit is refused by its sequence number.
4. A credit that cannot be applied (an operation this build does not know, or that refuses) is **parked**: it blocks nothing and loses nothing, and support can apply it later.

If the sender's server crashes after the debit, the entry is in the sender's key and is delivered at the sender's next load. Value is in transit, never lost and never doubled.

## Dropped items

A dropped item stays in the dropper's record, marked as on the ground, until someone picks it up. The pick-up is a transfer from the dropper to the picker. The item thus belongs to a key at every instant, and goes back to its owner if nobody takes it.

```luau
local drops = createDrops(playerData, inbox)
local swords = drops.kind({ name = "Bag.item", drop = markDropped, restore = unmark, transfer = handOver })

drops.drop(userId, swords, "sword-00f3", { id = "sword-00f3" })
local taken = drops.pickUp(otherUserId, "sword-00f3")
```

## Limits in version 1

- No sweeper runs unattended: a gift whose sender's server crashed waits for the sender's next load, or for a tool given a list of keys.
- An entry whose receiver can never take it (an erased record) is not returned to its sender yet.
- The quotas and retry delays are starting values until the bench fixes them.
