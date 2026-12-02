# Sessions

A **session** is one server holding one player's data, from the moment it loads that data to its last save. While a server holds a player's data, no other server can change it. Most games open and close sessions with one call:

<!-- example: concepts/bindPlayers -->
```luau
local store = Kura.createStore({ storeName = "mygame" })
local coins = store.slice({ key = "coins", default = { balance = 0 } })

-- A player joins: their data is loaded and this server holds it.
-- A player leaves: their data is saved one last time and let go.
Kura.bindPlayersAsync(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.", -- shown if the load fails
    sessionLost = "You joined another server.", -- shown if another server takes the player
})
```

=== "Stored while the player plays"

    ```json
    { "meta": { "owner": { "sessionId": "server-a#1", "epoch": 1, "lease": 30, "renewCount": 1 } } }
    ```

=== "Stored after they leave"

    ```json
    { "meta": { "owner": { "epoch": 1, "renewCount": 2 } } }
    ```

`meta.owner` names the session that holds the player; it has no `sessionId` once the player is let go. You never write it: this page says what it means for your game.

## What a session gives you

- **One writer.** Only the server holding the player's data saves it. A server that lost the player, even without knowing it yet, cannot write their data: every save checks who holds it, inside the data store's own update.
- **Changes that never wait.** `apply`, `update` and `read` work on the data in memory. The library saves in the background.
- **A known outcome for every save** (below).
- **Value that moves only when it is safe.** While the server is unsure it still holds the player, coins and items cannot leave: such calls answer `NotConfirmed`, and everything else goes on ([When value can move](moving-value.md)).

## Saves

A held player's data is saved every 10 seconds by default (the option [`renewSeconds`](../reference/options.md#renewseconds)), even when nothing changed: the same write tells other servers this one is alive. So **a server that crashes loses at most the last few seconds of play.** When the server shuts down, the library saves every player; there is nothing to write. `store.saveAsync(player.UserId)` saves now, for a moment that matters to your game.

Every save answers one of four outcomes:

| Outcome | Meaning |
|---|---|
| `Saved` | The data is in the data store. |
| `NotOwned` | Another server holds the player's data. Nothing was written, and this session ends (`sessionLost`). |
| `Failed` | The save cannot have landed. It is retried at once, with a growing delay. |
| `Unknown` | The call failed in a way that may still have written. The next save finds out and fires `saveResolved`. |

## Changing server

When a player joins server B while server A still holds their data (a teleport, or a quick rejoin):

1. B leaves a note in the player's key asking A to let go.
2. A's next save sees the note. A stops letting value out, then saves the player and lets go, in one write.
3. B sees the data free, takes it, and the player is loaded with everything A saved.

If A has crashed, B waits until A has clearly stopped saving (about 35 seconds with the default period), measured on B's own clock, then takes the data. A live server keeps saving, so it is never taken over by mistake, whatever the clocks of the two servers say.

A load that cannot finish in time (about 90 seconds) gives up: the player is sent away with your `loadFailed` message, and nothing of their data was changed. A failed load never writes a default over existing data. Rejoining the **same** server is handled on that server: the new load waits for the save already on its way.

## Where a player's data stands

`store.state(id)` says where the data of a player stands on this server, with no request: `"None"`, `"Loading"`, `"Held"`, `"Teleporting"` or `"Releasing"`. While it is loading, a second answer says what the load waits for: `"Reading"`, `"Waiting"` (another server still holds the player, step 2 above) or `"Resolving"`. A loading screen can use it:

<!-- example: concepts/loadingMessage -->
```luau
local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(player.UserId)
if state == "Loading" and phase == "Waiting" then
    showMessage(player, "Saving your data on your previous server...")
end
```

Annotate the two locals: the old type solver otherwise turns the answers into plain `string`.

## The last save

`store.beforeSave(hook)` runs before each save of a held player, and once more for the last one. `last` is true for that last save, and `reason` says why the session ends: `"Left"`, `"Released"`, `"Shutdown"`, `"Teleported"`, `"Requested"` (another server asked for the player), `"Replaced"`, `"Erased"` or `"LoadStopped"`. Closing a round when a player really leaves:

<!-- example: concepts/endRound -->
```luau
store.beforeSave(function(id, last, reason)
    if last and reason ~= "Teleported" then
        store.apply(id, endRound) -- saved by this same last save
    end
end)
```

When the session has ended, `store.signals.released` says how its last save ended and why. A game that binds its players itself releases one who left with `store.releaseAsync(session, "Left")`.

## Outages

When data store calls fail, sessions stay held: nobody is kicked and changes go on in memory. Saves are retried, and coins and items cannot leave a player until a save lands again. When the service comes back, the first `Saved` lets value move again; if another server took the player meanwhile, the answer is `NotOwned`, the session ends, and the progress made on the cut-off server is the only thing lost.

A player's data is never treated as abandoned just because nothing was written for a long time: after an hour-long outage, a server that wants the player still has to see the holder stay silent first.

## Time away and offline earnings

A game that pays for the time a player was away needs a duration two servers agree on. A server's `os.time` is not one: the clocks of two Roblox servers differ, sometimes by much more than seconds. So the library measures the time away with the clock of the **data store service**, which stamps every write of a key. `store.info(id)` gives, for a player this server holds:

| Field | What it is |
|---|---|
| `awaySeconds` | the time since the last save of the player's previous session, never below 0; `nil` on a first visit |
| `loaded` | when this session took the player's data, on the service's clock |
| `lastOwnerWrite` | the last save of the previous session, on the service's clock |
| `created` | when the player's data was first created |
| `sessions` | how many sessions the player had, this one included |

The time away is never shorter than the true time, and longer by one save period at most (10 seconds by default). Each session is told its own time away, so paying it at every load pays every second once; `nil` means pay nothing. The recipe [Offline earnings](../guides/recipes.md#offline-earnings) does it in a few lines. Never compute a duration from `os.time` and a date stored in the player's data.

## How much room the library takes

A data store key holds 4 MiB. Beside your slices, the library keeps under a kilobyte in a typical player's data (358 bytes at a first load), and 135 KiB at most with every module on and every limit full. The measured table, next to ProfileStore's, is on [Compared with ProfileStore](../comparison.md#what-each-keeps-in-a-record), and every field is listed on the [Internals](../internals.md#fields-of-a-saved-record) page.

How a load, a save and a release run step by step is on [Order of execution](order-of-execution.md).
