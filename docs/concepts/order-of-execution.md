# Order of execution

This page follows a player's data through the library, step by step: what runs, in which order, and where your game code is called. Each section has one diagram and a short explanation; the pages it links to give the details.

The diagrams use four participants:

| Participant | What it stands for |
|---|---|
| **Roblox** | the engine: a player arriving or leaving, `BindToClose`, `TeleportService` |
| **Game code** | your scripts and every function you gave the library: `run`, `validate`, listeners, `observe`... |
| **Library** | the instance `createPlayerData` returned, with the modules you turned on |
| **DataStore** | the key that holds the player's record |

Two facts hold everywhere on this page:

- **The data lives in memory.** `read`, `update`, `apply` and `applyAll` never touch the DataStore and never yield. A save writes what memory holds.
- **Every write of a record is one `UpdateAsync`** whose transform checks that this server still owns the record ([Sessions and the lease](sessions.md)).

## 1. A player joins

With `bindPlayers`, the library loads each player who arrives. A game with its own policy calls `loadAsync(userId)` itself; the steps are the same.

```mermaid
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: a player arrives (bindPlayers calls loadAsync)
    L->>D: fresh read of the key
    D-->>L: the record, or nothing for a new player
    L->>D: UpdateAsync (write 1): take the record, or ask its holder for it
    Note over L,D: inside the transform: refuse a record that is erased or newer,<br/>run the record migrations, then for each slice:<br/>decode, slice migrations, fill from the default, validate
    D-->>L: the record is now owned by this session
    L->>L: freeze every value, arm the periodic save
    Note over L: modules finish what a previous server left (resolveOnLoad)
    L->>G: signals.loaded(id)
    L->>G: signals.canMoveValueChanged(id, true)
    L->>G: each observe binder runs, and may return a cleanup
    G->>L: read, update, apply: the player plays
```

**What happens.** The library reads the key without the cache, then sends write 1. Write 1 only changes the header of the record (the owner and the epoch); the migrated, filled and validated data stays in memory and reaches the key with the first save, so a load can never put a default over existing data. When another server holds the record, write 1 writes a release request instead, and the library polls the key until the record is free, or until the holder stayed still long enough to be taken over ([Changing server](sessions.md#changing-server)). A load gives up after 90 seconds.

The migrations and the validators run inside the transform, and the transform may run more than once for one load: that is why they must be pure. A slice the record never had starts from its `default` (its `studio` value in Studio), already in its newest shape. A slice that does not decode, does not validate, or whose migration fails refuses the whole load (`Corrupt`, `MigrationFailed`, `NewerData`, `Erased`, `Yielded`): nothing is reset, and `bindPlayers` sends the player away with your `loadFailed` message.

Then the values are deep-frozen, the session's periodic save is armed, and each module resolves the load (a gift waiting in the inbox, a trade left undecided). Only after all of that does your game see the session: `read` answers, `loaded` fires, `canMoveValueChanged` says value can move, and your `observe` binders run, in that order.

A player who rejoins the same server while the old session is still releasing is handled here: the new load waits for that release instead of asking the DataStore who holds the record.

| | Your game code may | Your game code may not |
|---|---|---|
| Before `loaded` | declare slices, operations, totals and uniques (totals and uniques before the first load) | expect data: `read` answers `nil`, `update` and `apply` answer `NotLoaded` |
| In a migration, `validate`, a codec | compute from the value it is given | yield, read a clock, a random number or another slice (a record migration reads several slices) |
| In `loaded`, an `observe` binder | read, update, apply, start a system and return its cleanup | yield: the binder is stopped where it yields and reported |

## 2. A write

A write is an operation (`apply`, `applyAll`) or a plain `update` on a slice handle. Here, an operation:

```mermaid
sequenceDiagram
    autonumber
    participant G as Game code
    participant L as Library
    participant D as DataStore
    G->>L: apply(userId, operation, args) or applyAll(steps)
    L->>G: allow hooks, for each step (a reason refuses the call)
    L->>G: run(data, args), twice in Studio and tests (doubleRun)
    G-->>L: new value and result, or nil to refuse
    Note over L: freeze the new value, measure the totals and uniques,<br/>check the slice: validate, codec, maxBytes, then the record size
    Note over L: once every step ran: a slice a module reserves (Busy),<br/>and if value leaves, the canMoveValue rule (NotConfirmed, Closing, Closed)
    L->>L: keep every new value in memory, mark the slices changed
    L->>G: slice.changed(id, new, old, operation), for each slice
    L->>G: signals.applied(event), for each step
    L-->>G: the result: ok and value, or reason and detail
    Note over D: not touched: the next save writes the change
```

**What happens.** Each step runs on what the steps before it made, on a working copy: nothing is kept until every step was accepted. In Studio and in tests `run` is called twice on the same input and the two answers must be equal (`doubleRun`); a difference raises, naming the first path that differs. The amounts that move are measured by the library from the totals and uniques declared on the slice, never declared by the operation.

Once every step passed its checks, the library looks at the change as a whole. If it lowers a total or drops a unique item, **value leaves the record**, and that is allowed only while this server's ownership is confirmed ([When value can move](moving-value.md)). Then all the slices are kept, and only then are the listeners told: a `changed` listener finds the record as all the steps left it. `changed` and `applied` fire synchronously, before `apply` returns.

A plain `update` follows the same road with three differences: the reservation of a module is checked first (before the allow hooks, and `edit` is then not called), it fires `changed` but not `applied`, and it is not checked against the canMoveValue rule. An update that lowers a total raises in Studio and in tests (`strictUpdates`); in production it is applied, counted and reported, because value must leave through an operation ([Named operations](operations.md)).

| | Your game code may | Your game code may not |
|---|---|---|
| In `run` or an `edit` | change the private copy in place and return it (`writes = "copy"`), or clone along the path (`"clone"`); return `nil` to refuse | yield, read a clock or a random number, change state outside the value |
| In an allow hook | return a reason (`"Limited"`...) or `nil` | yield: a hook that raises or yields is reported and refuses nothing |
| In `changed`, `applied` | send the new value to the client, call `update` or `apply` again | yield: the listener is stopped and reported, the change already happened |

## 3. A save

A save is the only moment the DataStore is written while a player plays.

```mermaid
sequenceDiagram
    autonumber
    participant G as Game code
    participant L as Library
    participant D as DataStore
    Note over L: a trigger: the periodic timer (about every 10 s), saveAsync,<br/>a module (a purchase), a teleport or a release
    L->>L: request budget: a periodic save that can wait is put back, at most 20 s after the last one
    L->>G: beforeSave collectors, for each slice that has some
    G-->>L: a new value for the slice, or nil
    L->>L: snapshot: revision + 1, encode the slices (codecs)
    L->>D: UpdateAsync (write 2)
    Note over D: transform: still this owner and epoch? this revision not written yet?<br/>replace the slices, merge the module zones, keep every other zone,<br/>refuse a record of 4 MiB or more
    D-->>L: written, cancelled, an error, or no answer
    L->>L: outcome: Saved, NotOwned, Failed or Unknown. Saved restarts the lease
    L->>G: signals.saved(id, outcome, revision)
    Note over L: modules hear the outcome (afterSave): a purchase is answered here
    L->>G: signals.canMoveValueChanged(id, can), if the answer changed
    L->>L: arm the next save: a period later, or a retry after 1, 2, 4, 8 s
```

**What triggers it.** A change does **not** trigger a save: it marks its slice changed, and the next save carries it. Saves come from:

- the **periodic timer** of each session, about every 10 seconds. This save is also the renewal of the lease, so it is sent even when nothing changed. When the request budget of the server is low, a periodic save that only renews, or carries changes, waits for room, but never more than 20 seconds after the last one;
- **`saveAsync(id)`**, for a moment that matters to the game. It is limited to 6 per record per minute, and refused while the budget is low (`Failed`, nothing lost: the periodic save writes the change);
- a **module**, when its work must be durable now (a developer product, a transfer);
- a **teleport** or a **release** (sections 4 to 6).

A session sends one write at a time: a save asked while another is on its way is queued, and two queued saves become one.

**What happens.** The `beforeSave` collectors run first, so a feature that keeps state outside the slice (ammunition on an instance) hands it over; a value a collector returns is checked like any write, and does not fire `changed`. The snapshot is taken when the call leaves: every change made before that goes out in this save. The transform is pure and the service may run it several times. It writes only if this session still owns the record (the **storage fence**) and if this revision is newer than the last one stored, so a late copy of an old save never puts older data back. Zones of modules this server does not run are carried through unchanged ([Modules as plug-ins](modules.md)).

`NotOwned` means another server took the record: the session ends and `sessionLost` fires (`bindPlayers` sends the player away). `Failed` and `Unknown` keep the session, retry with back-off, and stop value moving until a save lands; a later write settles an `Unknown` and fires `saveResolved`. A save that finds a release request from another server stops value moving and releases the record (section 4, with the reason `Requested`).

| | Your game code may | Your game code may not |
|---|---|---|
| In a `beforeSave` collector | return a new value for its slice, or `nil` | yield: the slice keeps its value, the save goes on, and it is reported |
| In `saved` | log, count, update the interface | yield, so no `saveAsync` there (it yields) |

## 4. The player leaves

```mermaid
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: the player leaves (bindPlayers calls releaseAsync)
    L->>L: the session is Releasing: value stops moving, updates are refused
    L->>G: signals.canMoveValueChanged(id, false), if value could move
    Note over L: wait up to 5 s for a slice a module reserves (a trade being decided)
    L->>G: beforeSave collectors, for the last time
    L->>D: UpdateAsync (write 2): save and clear the owner, in one write
    D-->>L: Saved
    L->>G: signals.saved(id, "Saved", revision)
    Note over L: the session leaves the tables: read answers nil
    Note over L: modules hear the outcome (afterSave)
    L->>G: the cleanups the observe binders returned
    L->>G: signals.released(id, "Saved")
```

**What happens.** From the moment the release starts, the data is read-only: `update` and `apply` answer `Releasing`, so nothing the player does in the last instants can be lost between the snapshot and the reply. The release is a save that also clears the owner; the record is free for the next server at once, with no lease to wait for.

A release that fails is tried again with back-off for 25 seconds. If it still did not land, the session ends with `Unknown` (`released(id, "Unknown")`): the lock stays in the key with the last saved data, and the next server takes the record over once the lease ran out (about 35 seconds).

| | Your game code may | Your game code may not |
|---|---|---|
| In a cleanup of `observe` | stop what the binder started, read the last state you kept | expect to change the record: the session is over |
| In `released` | log, free what you kept for that player | `update` or `apply` for that player: `NotLoaded` |

## 5. The server shuts down

### Shutdown (`BindToClose`)

The library registers its own `BindToClose` when the instance is created: there is nothing to write.

```mermaid
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: BindToClose calls the library
    L->>L: the server is closing: new loads answer Closing, value stops moving
    L->>L: modules hand over what they hold (beforeClose), at most 5 s
    loop every session, all at the same time
        L->>G: beforeSave collectors, for the last time
        L->>D: UpdateAsync (write 2): save and release
        D-->>L: Saved
        L->>G: observe cleanups, then signals.released(id, "Saved")
    end
    L-->>R: returns once every session ended, within 25 s
```

**What happens.** The closing mark is final: from here every load answers `Closing`, and every move of value is refused with `Closing`. The modules are told first (an audit flushes its last batch). Then every session is released as in section 4, all at once, including loads still running and releases already on their way. Every call and every wait is cut to what is left of 25 seconds, so the callback returns before Roblox stops waiting.

### An announced restart (`ServerRestartScheduled`)

```mermaid
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: ServerRestartScheduled(restartAt)
    L->>D: save every held record now
    Note over L: nothing is closed or released, periodic saves go on
    G->>L: the players keep playing: read, update, apply
    L->>D: 10 s before restartAt: save every held record again
    R->>L: the real shutdown, whenever it comes
    L->>D: BindToClose, as above: save and release every record
```

**What happens.** A restart can come well after the time it announced, so the library keeps every session open and only makes sure little is lost: one save at the announcement, one shortly before. If your game wants the players elsewhere first, move them when the event fires, with `teleportAsync`.

| | Your game code may | Your game code may not |
|---|---|---|
| During a shutdown | let the library release everything | start a move of value or a load: both answer `Closing` |
| During an announced restart | teleport players away, keep playing | expect the sessions to have been released: they are still held |

## 6. A teleport to another place

```mermaid
sequenceDiagram
    autonumber
    participant G as Game code
    participant L as Library
    participant D as DataStore
    participant P as Other place
    G->>L: teleportAsync(userId, send, cancelled)
    L->>L: the session is Teleporting: read-only, value stops moving, no periodic save
    Note over L: wait up to 5 s for a slice a module reserves, or answer Busy
    L->>G: beforeSave collectors, for the last time
    L->>D: UpdateAsync (write 2): save and release, tried once
    alt Saved
        D-->>L: Saved
        L->>G: observe cleanups, then signals.released(id, "Saved")
        L->>G: send(): your TeleportService call, and only now
        P->>D: the destination loads the record (section 1): it is free, no wait
    else Failed or Unknown
        L-->>G: SaveFailed or SaveUnknown: the player stays, with a session here
    end
```

**What happens.** The teleport is a release (section 4) whose write is tried once, followed by your `send` only when that write is `Saved`. Nothing of value travels with the player: the destination loads the record from the key and finds it free.

When the teleport does not happen, the answer says why. In most cases the player keeps a session on this server:

- `SaveFailed`: the write cannot have landed. The same session goes on, and value can move again after its next `Saved`.
- `SaveUnknown`: the write may have landed. The profile stays read-only, and the next write, sent at once in the background, tells: either the session is held again, or the release had landed and the record is loaded again here.
- `SendFailed`: saved and released, then `send` raised. The record is loaded again on this server, and `loaded` fires again.
- `Busy`: a reserved slice was still busy after 5 seconds. Nothing was written.
- `Releasing`: the player left meanwhile, or another release took the record. The player is not sent.
- `NotOwned`, `ReloadFailed`: another server took the record, or the record could not be loaded again after `send` raised. The session is over, and `sessionLost` tells it.

`bindPlayers` also listens to `TeleportInitFailed`: a player who was sent but never left gets their record loaded again.

| | Your game code may | Your game code may not |
|---|---|---|
| Between the call and `send` | show a loading screen | write to that player: the profile is read-only (`Releasing`) |
| In `send` | call `TeleportService:TeleportAsync`, which yields | put value in `TeleportData` |
| After a refusal | try again later, or keep the player here | assume the player is gone: they still have a session |

## Where your code runs

Every function you give the library, when it runs, and its rule. **No yield** means: run in a coroutine of its own, and stopped where it yields ([Getting started, section 14](../getting-started.md#14-game-code-must-not-yield)). **Pure** means: its answer depends only on its arguments, with no clock, no random number and no outside state.

| What you give | Given to | When it runs | Rule |
|---|---|---|---|
| `default`, `studio` | `slice` | at a load, for a slice the record never had (copied) | a plain value |
| `validate` | `slice` | at a load, and at every write of the slice (also on a collector's value) | pure, no yield, returns `true` to accept |
| `codec` (`encode`, `decode`) | `slice` | `decode` at a load, `encode` at every write check and every save | pure, no yield |
| `migrations` of a slice | `slice` | at a load, inside the transform of write 1, possibly more than once | pure, no yield |
| `up` (and `down`) | `recordMigration` | at a load, before the slice migrations | pure, no yield |
| `measure` | `slice.total` | before and after every write of the slice | pure, no yield |
| `list` | `slice.uniques` | before and after every write of the slice | pure, no yield |
| `run` | `slice.operation` | at each `apply`, `applyAll` step and module transfer; twice in Studio and tests | pure, no yield; returns the new value (or `nil`) and a result |
| `once` | `slice.operation` | after `run`, when the step passed its checks | pure, no yield; returns the id of the step |
| `edit` | `slice.update` | at the call, twice in Studio and tests | no yield; returns the new value or `nil` |
| allow hook | `allow` | before every operation and plain update of the game, and the debits of the modules; never before a credit or a purchase grant | no yield; returns a reason or `nil` |
| listener | `slice.changed` | after a change is kept, synchronously | no yield; may write again |
| collector | `slice.beforeSave` | at every save, before the snapshot | no yield; returns a new value or `nil` |
| binder | `observe` | at `loaded`, and at once for every session already held | no yield; may return a cleanup |
| cleanup | returned by a binder | when the session ends, for any reason | an error is reported |
| listener | `playerData.signals.*` | when the signal fires, synchronously | no yield |
| `cancelled` | `loadAsync`, `teleportAsync` | polled while the call waits | returns `true` once the player is gone |
| `send` | `teleportAsync` | once, after the write that releases is `Saved` | may yield; an error loads the record again here |
