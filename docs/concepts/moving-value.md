# When value can move

Coins and items can leave a player only while this server is sure it still holds the player's data. The rest of the time such a call is refused with `NotConfirmed`, and **the player keeps playing**: reads, updates and gains go on as usual. A game sees it in one place, a button it greys out:

<!-- example: concepts/shopButton -->
```luau
-- Now: true while this server is sure it holds the player's data.
setShopEnabled(player.UserId, store.canMoveValue(player.UserId))

-- Later: called each time the answer changes, for any player of this server.
store.signals.canMoveValueChanged.connect(function(id, can)
    setShopEnabled(id, can)
end)
```

In normal play value can move as soon as the player is loaded, and cannot for a moment while a save is retried. A long spell means the data store service is failing for this server.

What counts as value is what your slices declare in their `valuables`: coins, items, anything a player can buy, trade or lose ([Declare what has value](../getting-started.md#declare-what-has-value)). A game that declares none never meets this page.

## What it refuses, and what it never refuses

A spend refused while value cannot move answers:

```text
{ ok = false, reason = "NotConfirmed" }
```

and nothing is stored: the coins stay where they are. Ask the player to try again in a moment.

| Refused while value cannot move | Never refused |
|---|---|
| An operation or an `applyAll` that lowers an amount of the `valuables` or drops a unique item | An operation or an update that only adds value: a gameplay gain |
| The delivery of a purchase (`processAsync` answers `NotProcessedYet`, and Roblox asks again later) | Reads, `changed` and the other signals |
| A gift or a letter sent through the inbox | Saves, the release, the teleport |
| Starting a trade, and its commit | |

## When value cannot move

`canMoveValue` is true when this server holds the player, is not shutting down, and its last save landed (`Saved`) recently enough: by default, value stops moving 25 seconds after the last save that landed. Otherwise:

| Cause | Why value cannot move |
|---|---|
| No save landed for a while | Another server may be about to take the player. |
| The last save `Failed` or is `Unknown` | A failing save may be the first sign that another server took the player. |
| The player is leaving | Another server asked for the player, the player is leaving, or the server is shutting down. |
| The load reported an error | Until the first `Saved` after it, the server cannot be sure it holds the player. |
| An `unlocked` store | It has no owner, so value never moves there. |
| A module blocks it | A trade is in progress on the slice (`"Busy"`), a feature is closed (`"Closed"`), support holds the player. |

It is computed at each call, from the clock, not by a timer: a server that wakes from a long pause cannot move value, whatever order its code resumes in.

## Why it exists

Saves are already safe: a server that lost a player cannot save their data. So in a game with **no gifts, trades or purchases** this has no visible effect.

It matters as soon as value can leave without a save of the player's data: a gift handed to another player, an item dropped for someone else, a purchase answered `PurchaseGranted`. Without it, a server that lost a player without knowing it could keep giving away that player's coins until it hears. Measured on ProfileStore in the same simulation, that window lasted up to 236 seconds when a message was lost ([Compared with ProfileStore](../comparison.md)).
