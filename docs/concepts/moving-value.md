# When value can move

Value **can move** while this server is sure it still holds the player's data. It is not a permission: nothing grants it and the game cannot ask for it. It follows, at each call, from how recently a save of this server landed. While value cannot move, nothing of value may leave the player and no purchase is delivered, and such a call is refused with the reason `"NotConfirmed"`. **The player keeps playing.** Reads, updates and operations that only add value go on as usual, and are saved when the server can save again.

What counts as value is what your slices declare in their `valuables`: coins, items, anything a player can buy, trade or lose. A game that declares none never meets this page.

## What it gates, and what it never gates

| Refused while value cannot move | Never refused |
|---|---|
| An operation or an `applyAll` that lowers an amount of the `valuables` or drops a unique item | An operation or an update that only adds value: a gameplay gain |
| The delivery of a purchase (`processReceipt` answers `NotProcessedYet`, and Roblox asks again later) | Reads, `changed` and the other signals |
| A gift or a letter sent through the inbox | Saves, the release, the teleport |
| Starting a trade, and its commit | |

## When value cannot move

`canMoveValue` is true when this server holds the player, is not shutting down, its last save that answered was `Saved`, and that save is recent enough (by default, value stops moving 25 seconds after the last save that landed). Otherwise:

| Cause | Why value cannot move |
|---|---|
| No save landed for a while | Another server may be about to take the player. |
| The last save `Failed` or is `Unknown` | A save that fails may be the first sign that another server took the player. Value cannot move until a save lands. |
| The player is leaving | Another server asked for the player, the player is leaving, or the server is shutting down. |
| The load landed but reported an error | Until the first `Saved` after it, the server cannot be sure it holds the player. |
| An `unlocked` store | It has no owner: two servers may hold the same data at once, so value never moves there. |
| A module blocks it | A trade is in progress on the slice (`"Busy"`), a switch is off (`"Closed"`), support holds the player. |

This is not a timer: it is computed at each call, from the clock. A server that wakes from a long pause cannot move value, whatever order its code resumes in.

## Why it exists

Saves are already safe: a server that lost a player cannot save their data. So in a game with **no gifts, trades or purchases** this state has no visible effect; a server that lost a player can only lose its own progress, which it could not save anyway.

It matters as soon as value can leave without a save of the player's data: a gift handed to another player, an item dropped for someone else to pick up, a purchase answered `PurchaseGranted`. Without it, a server that lost a player without knowing it could keep giving away that player's coins for as long as it takes to hear. Measured on ProfileStore in the same simulation, that window lasted up to 236 seconds when a message was lost ([Compared with ProfileStore](../comparison.md)).

## Show it in the interface

A shop button that fails when clicked is worse than one that is greyed out. The game can ask at any moment, and is told when the answer changes:

```luau
local can = store.canMoveValue(userId) -- never yields

store.signals.canMoveValueChanged.connect(function(id, can)
    -- grey out the shop and the trade button of player `id` while `can` is false
end)
```

In normal play value can move as soon as the player is loaded, and cannot for a moment while a save is being retried. A long spell means the data store service is failing for this server.
