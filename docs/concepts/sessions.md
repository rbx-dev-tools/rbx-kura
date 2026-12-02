# Sessions

A **session** is one server's hold on one player's data, from the moment it loads that data to the moment it saves it for the last time and lets it go. While a server holds a player's data, it is the only server that can change it: another server that tries to save over it is refused by the data store itself. `bindPlayersAsync` opens a session when a player joins and closes it when they leave, so most games never touch a session directly.

This page says what a session means for your game: what is saved and when, what happens when a player changes server, what an outage does, and how to measure the time a player was away.

## What a session gives you

- **One writer.** Only the server holding the player's data saves it. A server that lost the player, even without knowing it yet, cannot write their data: every save checks who holds it, inside the data store's own update.
- **Synchronous changes.** `apply`, `update` and `read` work on the data in memory and never wait. The library saves in the background.
- **A known outcome for every save.** Each save says whether it landed (see below).
- **Value that moves only when it is safe.** While the server is not sure it still holds the player (a save has not landed for a while, the player is changing server), coins and items cannot leave the player: such calls answer `NotConfirmed`, and everything else goes on. See [When value can move](moving-value.md).

## Saves

A held player's data is saved every few seconds (every 10 seconds by default, the option [`renewSeconds`](../reference/options.md#renewseconds)). The same write tells other servers that this server is alive, so it happens even when nothing changed. One consequence matters to a game: **a server that crashes loses at most the last few seconds of play.** When the server shuts down, the library saves every player; there is nothing to write.

Every save answers one of four outcomes:

| Outcome | Meaning |
|---|---|
| `Saved` | The data is in the data store. |
| `NotOwned` | Another server holds the player's data. Nothing was written, and this session ends (`sessionLost`). |
| `Failed` | The save cannot have landed. It is retried at once, with a growing delay, not at the next period. |
| `Unknown` | The call raised with anything else, or never answered. The save may have landed: the next save finds out and fires `saveResolved`. |

## Changing server

When a player joins server B while server A still holds their data (a teleport, or a quick rejoin):

1. B leaves a note in the player's key asking A to let go.
2. A's next save sees the note. A stops letting value out at once, then saves the player and lets go, in one write.
3. B sees the data free, takes it, and the player is loaded with everything A saved.

If A has crashed, B waits until A has clearly stopped saving (about 35 seconds with the default period), measured on B's own clock, then takes the data. A server that is alive keeps saving every period, so it is never taken over by mistake, whatever the clocks of the two servers say.

A load that cannot finish in time (about 90 seconds by default) gives up: the player is sent away with the message you gave `bindPlayersAsync`, and nothing of their data was changed. A failed load never writes a default over existing data.

Rejoining the **same** server is handled on that server: the new load waits for the save already on its way.

## Where a player's data stands

`store.state(id)` tells a script where the data of an id stands on this server, with no request: `"None"` (not loaded here, or already released), `"Loading"`, `"Held"`, `"Teleporting"` or `"Releasing"`. While it is loading, the second answer says what the load waits for: `"Reading"` the data store, `"Waiting"` while another server still holds the player (step 2 above), or `"Resolving"` until `loaded` fires. A loading screen can show "saving your data on your previous server" from it:

```lua
local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(player.UserId)
if state == "Loading" and phase == "Waiting" then
    showMessage(player, "Saving your data on your previous server...")
end
```

Annotate the local: the old type solver turns the literals a call answers into `string` in a local with no annotation.

When a session ends, `released` says how its last save ended and why the session ended: `"Left"`, `"Released"`, `"Shutdown"`, `"Teleported"`, `"Requested"` (another server asked for the player), `"Replaced"`, `"Erased"` or `"LoadStopped"`. The `beforeSave` hooks get the same reason on the last save, so a game can, for example, close a round only on a real departure:

```lua
store.beforeSave(function(id, last, reason)
    if last and reason ~= "Teleported" then
        store.apply(id, endRound)
    end
end)
```

A game that binds its players itself releases a player who left with `releaseAsync(session, "Left")`.

## Outages

When data store calls fail, sessions stay held: nobody is kicked and changes go on in memory. Saves are retried. Coins and items cannot leave a player until a save lands again. When the service comes back, the first `Saved` lets value move again; if another server took the player meanwhile, the answer is `NotOwned`, the session ends, and the progress made on the cut-off server is the only thing lost.

A player's data is never treated as abandoned just because nothing was written for a long time: after an hour-long outage, a server that wants the player still has to see the holder stay silent first.

## Time away and offline earnings

A game that pays for the time a player was away (offline earnings), or that gives a reward once a day, needs a duration that two servers agree on. A server's `os.time` is not one: the clocks of two Roblox servers differ, by seconds and sometimes by much more. So the library measures the time away with the clock of the **data store service**, which stamps every write of a key.

`store.info(id)` gives, for the player this server holds:

| Field | What it is |
|---|---|
| `created` | when the player's data was first created, on the service's clock |
| `loaded` | when this session took the player's data, on the service's clock |
| `lastOwnerWrite` | the last save of the player's previous session, on the service's clock |
| `awaySeconds` | `loaded - lastOwnerWrite`, never below 0 |
| `sessions` | how many sessions the player had, this one included |

**How close it is.** The time away is never shorter than the true time between the player's last save and this load, and longer by **one save period at most** (10 seconds by default): when a server crashes, its last save that landed was at most one period before the crash. A gift or a support order written while the player was away does not count as one of the player's saves, so it never shortens the time away.

**When there is no time away.** `awaySeconds` is `nil`, never a guess, on a player's first session, for a tool that loads data without a player, in the `unlocked` mode, and in a view. Treat it as a first visit: pay nothing.

**Paying once.** Each session is told its own time away, measured from the end of the session before, so paying it at every load pays every second once. The recipe [Offline earnings](../guides/recipes.md#offline-earnings) does it in a few lines. A payment made at the load is saved with the first save, like any change: a crash before that save loses it, and the next load has no time away to pay, so the player is never paid twice.

Never compute a duration from `os.time` and a date stored in the player's data.

## How much room the library takes

A data store key holds 4 MiB. Your slices are the data; the library keeps a small header next to them (who holds the player, the purchases already granted, gifts on their way):

| A player's data | The library's share | Of 4 MiB |
|---|---:|---:|
| A game that uses the core only, a player's first load | 445 bytes | 0.011 % |
| Core, receipts, inbox and orders, after an hour with 3 purchases, 2 gifts sent, 2 received and one support order | 714 bytes | 0.017 % |
| Every module on and every limit full | 431 KiB | 10.5 % |

So the library takes less than a kilobyte in a typical player's data, and at most about 431 KiB. Most of the worst case is support orders waiting (the orders module); a game that does not turn it on never pays it. ProfileStore keeps about 310 bytes in a fresh profile, for comparison ([Compared with ProfileStore](../comparison.md#what-each-keeps-in-a-record)).

How sessions are built, step by step, is described with the other [internals](../internals.md) of the library.
