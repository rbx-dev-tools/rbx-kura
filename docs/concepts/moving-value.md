# When value can move

Value **can move** while this server is sure it still owns the record. It is a state of ownership, not a permission: nothing grants it and the game cannot ask for it. It follows from the lease, at each call. While value cannot move, nothing of value may leave the record and no purchase is delivered, and such a call is refused with the reason `"NotConfirmed"`. **The player keeps playing.** Reads, updates and operations that only add value go on as usual, and are saved when the server can save again.

The library uses "freeze" for one thing only, the immutability of the values it hands out ([values](../values.md)). This page is about something else.

## What it gates, and what it never gates

| Gated: refused while value cannot move | Never gated |
|---|---|
| An operation or an `applyAll` that lowers a declared total or drops a unique item | An operation or an update that only adds value: a gameplay gain |
| The delivery of a purchase (`processReceipt` answers `NotProcessedYet`): a receipt is a credit, and it is gated | Reads, `changed` and the other signals |
| A gift or a letter sent through the inbox | Saves, the release, the teleport |
| Starting a transaction, and its commit | |

## When value cannot move

`canMoveValue` is true when the session is held, the server is not closing, the last save that spoke was `Saved`, and the lease has more than its margin left. Otherwise:

| Cause | Why value cannot move |
|---|---|
| The lease ran out of margin | The last confirmed save is older than the lease minus its margin. Another server may be about to take the record. |
| The last save `Failed` or is `Unknown` | A save that fails may be the first sign that the record was taken. Value cannot move until a save lands, however fresh the lease. |
| A release is under way | Another server asked for the record, or the player is leaving, or the server is shutting down. |
| The record was acquired by a retry | The first attempt landed but reported an error. Until its first `Saved`, the session has no lease (a hole the model checker found). |
| An `unlocked` instance | It has no owner and no lease: two servers may hold the record at once, so value never moves there. |
| A plug-in blocks it (`moveBlocked`) | A trade is in progress on the slice (`"Busy"`), a switch is off (`"Closed"`), support holds the record. |

This is not a state with a timer: it is computed at each call, from the clock. A server that wakes from a long pause cannot move value, in whatever order its threads resume.

## Why it exists

Writes are already fenced: a server that lost a record cannot save it. So in a game with **no transfers** this state has no visible effect; a stale server can only lose its own progress, which its writes would not keep anyway.

It matters as soon as value can leave memory without a write of the record: a gift handed to another player, an item dropped for someone else to pick up, a purchase answered `PurchaseGranted`. Without it, a server that lost a player's record without knowing it can keep giving away that player's coins for as long as it takes to hear. Measured on ProfileStore in the same simulation, that window lasted up to 236 seconds when the release message was lost ([Compared with ProfileStore](../comparison.md)).

## Show it in the interface

A shop button that fails when clicked is worse than one that is greyed out. The game can ask at any moment, and is told when the answer changes:

```luau
local can = playerData.canMoveValue(userId) -- never yields

playerData.signals.canMoveValueChanged.connect(function(id, can)
    -- grey out the shop and the trade button of player `id` while `can` is false
end)
```

In normal play value can move as soon as the record is loaded (the write of the load confirms the ownership), and cannot for a moment while a save is being retried. A long spell means the DataStore service is failing for this server.
