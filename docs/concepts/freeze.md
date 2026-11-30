# Freeze of value

A profile is **frozen** when this server cannot be sure it still owns the record. While it is frozen, nothing of value may leave it: operations that lower a declared total, transfers to other players or keys, and the shop are refused with the reason `"Frozen"`. **The player keeps playing.** Reads, updates and operations that only add value go on as usual, and are saved when the server can save again.

## When a profile is frozen

| Cause | Why it freezes |
|---|---|
| The lease expired | The last confirmed save is older than the lease minus its margin. Another server may be about to take the record. |
| The last save `Failed` or is `Unknown` | A save that fails may be the first sign that the record was taken. Value stays frozen until a save lands, however fresh the lease. |
| A release is under way | Another server asked for the record, or the player is leaving, or the server is shutting down. |
| The record was acquired by a retry | The first attempt landed but reported an error. Until its first `Saved`, the session has no lease (a hole the model checker found). |
| A module says so | A trade is in progress on the slice (`"Busy"`), a switch is off (`"Closed"`), support froze the record. |

The freeze is not a state with a timer: it is computed at each call, from the clock. A server that wakes from a long freeze is frozen in whatever order its threads resume.

## Why it exists

Writes are already fenced: a server that lost a record cannot save it. So in a game with **no transfers** the freeze has no visible effect; a stale server can only lose its own progress, which its writes would not keep anyway.

The freeze matters as soon as value can leave memory without a write of the record: a gift handed to another player, an item dropped for someone else to pick up, a purchase answered `PurchaseGranted`. Without it, a server that lost a player's record without knowing it can keep giving away that player's coins for as long as it takes to hear. Measured on ProfileStore in the same simulation, that window lasted up to 236 seconds when the release message was lost ([Compared with ProfileStore](../comparison.md)).

## Show it in the interface

A shop button that fails when clicked is worse than one that is greyed out. The game can ask at any moment, and is told when the answer changes:

```luau
local open = playerData.exitsOpen(userId) -- never yields

playerData.signals.exitsChanged.connect(function(id, open)
    -- grey out the shop and the trade button of player `id` while `open` is false
end)
```

In normal play a profile is frozen for a moment after it loads (until the first save lands) and while a save is being retried. A long freeze means the DataStore service is failing for this server.
