# Options

Every option has a safe default: a game that sets nothing is protected. An option is a trade-off you may tune, never a guarantee you can switch off.

## Where an option is set

An option is written next to the other fields, at one of three **scopes**: the instance (`createStore`), a slice (`slice`) or an operation (`slice.operation`). The narrowest one wins: an operation over its slice, a slice over the instance.

<!-- example: reference/optionScopes -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

return function(services: Kura.Services)
    -- The instance: for every slice that sets nothing itself.
    local store = Kura.createStore({
        services = services,
        storeName = "mygame",
        maxBytes = 100000,
        debug = false, -- switched live with `store.setDebug(true)`
    })
    -- One slice: a big one, with a limit of its own, cloned instead of copied.
    local plots = store.slice({
        key = "plots",
        default = { parts = {} :: { [string]: number } },
        maxBytes = 500000,
        writes = "clone",
    })
    -- One operation: it copies, although its slice clones.
    local clear = plots.action({
        name = "Plots.clear",
        writes = "copy",
        run = function(data)
            table.clear(data.parts)
            return data, nil
        end,
    })
    local place = plots.operation({
        name = "Plots.place",
        run = function(data, part: { id: string, kind: number })
            local parts = table.clone(data.parts) -- clone mode: clone along the path you change
            parts[part.id] = part.kind
            return { parts = parts }, nil
        end,
    })
    return { store = store, plots = plots, place = place, clear = clear }
end
```

Two mistakes raise at the declaration, so a typo never keeps a default silently:

```text
createStore: "freezeValue" is not an option; known here: acknowledgedReset, budgetReserve, debug, detectYields, ...
the option "writes" takes a writes, not cloned
```

## Forced in Studio and tests

Some options are **development checks**: they catch a bug of the game before a player meets it. In Studio and under the test world (`createMemoryWorld`) they are **forced** on, whatever you wrote. Turning one off there is ignored, with one warning for each option of an instance:

```text
the option freezeValues = false is ignored in studio: this check stays on there
```

On a live server your value is used. What decides is where the code runs, as the services say it, not the store name you give. "As set" in the table means Studio uses your value like a live server.

## Every option

| Option | Scopes | Default | Studio and tests |
|---|---|---|---|
| [`mode`](#mode) | instance | `"session"` | as set |
| [`writes`](#writes) | instance, slice, operation | `"copy"` | as set |
| [`maxBytes`](#maxbytes) | instance, slice | 262,144 | as set |
| [`refuseBuffers`](#refusebuffers) | instance, slice | off | as set |
| [`budgetReserve`](#budgetreserve) | instance | 0.5 | as set |
| [`renewSeconds`](#renewseconds) | instance | 10 | as set |
| [`debug`](#debug) | instance | off | as set |
| [`freshReadBeforeWrite`](#freshreadbeforewrite) | instance | off | as set |
| [`rollout`](#rollout) | instance | `"atOnce"` | as set |
| [`freezeValues`](#freezevalues) | instance, slice | on | forced |
| [`detectYields`](#detectyields) | instance | on | forced |
| [`strictUpdates`](#strictupdates) | instance | off | forced |
| [`doubleRun`](#doublerun) | instance, slice | off | forced |
| [`replayCheck`](#replaycheck) | instance, slice | off | forced |
| [`validateEveryWrite`](#validateeverywrite) | instance, slice | off | forced |
| [`viewSeconds`](#viewseconds) | instance | 30 | as set |
| [`viewEntries`](#viewentries) | instance | 200 | as set |
| [`viewReadsPerMinute`](#viewreadsperminute) | instance | 60 | as set |
| [`storage`](#storage) | instance | `"auto"` | as set |
| [`unknownSlices`](#unknownslices) | instance | `"keep"` | as set |
| [`freshOnJoin`](#freshonjoin) | instance | off | as set |

### `mode`

The rules the records of this instance follow.

- `"session"`: one server owns a record at a time, and value is protected. **Keep it** for anything a player owns.
- `"unlocked"`: no owner, for data with no value, such as settings. A save writes only the slices this server changed, and the last such write wins per slice. A change can be lost to another server's change of the same slice up to one renewal period after a server hop, and at a crash. `canMoveValue` is always false, and a slice with `valuables` or a module that moves value is refused.

An `unlocked` instance never takes a record a `session` instance wrote (the load answers `OtherMode`): a game that uses both gives each instance its own `game` prefix.

### `writes`

What `run` and `edit` are given.

- `"copy"`: a private deep copy, which the function may change in place and return. The library keeps the identity of every table that did not change.
- `"clone"`: the frozen value itself; the function clones along the path it changes (`table.clone`), and a forgotten clone raises.

**Change it** to `"clone"` for a big slice. On a live server a copy of an inventory of 2,000 items cost 4.5 to 6.4 ms per operation, against a few microseconds for manual clones; on ordinary slices it costs under 60 µs. Studio tells you which slice: a copy over about 1 ms warns once.

```text
a write of slice "bag" took 4.80 ms in copy mode: declare it with writes = "clone" and clone along the path each operation changes
```

A plain `update` follows its slice's setting; an operation may set its own.

### `maxBytes`

The largest encoded size of one slice, in bytes of JSON. A change that passes it is refused with `TooLarge` and nothing changes. **Raise it** for a slice that holds a build or a long list. A key holds 4 MiB for all the slices together, and this version checks each slice, not their sum.

### `refuseBuffers`

Refuses a buffer in the stored value of a slice. A data store keeps the bytes of a buffer, but a tool that reads the stored JSON sees base64. **Turn it on** for a slice your tools must read.

### `budgetReserve`

The share of each request budget (the server's and the experience's) left to your game's own data store requests. The library keeps its writes within the rest: saves with changes may use up to 95 % of a budget, pure renewals 85 %, and when the room is short the renewals stretch, up to two [renewal periods](#renewseconds) apart. 0.5 leaves your game half of what each player brings and the whole base of the experience; raise it when your game makes many requests of its own.

### `renewSeconds`

The renewal period, in seconds: how often a session saves its records and renews its hold on them. **10 by default**, accepted **from 10 to 30**; `createStore` raises on any other value. The rest of the session follows from it: a server holds a player for three periods after its last save landed (a server whose saves fail stops letting value leave five seconds before that ends), a save waiting for the request budget waits two periods at most, the second save before an announced restart comes one period ahead, and a load gives up 60 seconds after the hold of the server it waits for would end.

| Renewal every | Writes per player per minute | Share of the experience's writes on a full server | Lost at worst by a crash | A crashed server's players load again after |
|---|---|---|---|---|
| **10 s** (default) | 6 | 26.3 % | about 10 s | about 35 s |
| 20 s | 3 | 12.9 % | about 20 s | about 70 s |
| 30 s | 2 | 8.6 % | about 30 s | about 100 s |

A longer period writes less and leaves more of the budget to your game, and loses more on a crash and makes the players of a crashed server wait longer to load. A normal handover (a teleport, a server change, a shutdown) waits for none of this: the holder is asked for the record and gives it, in 1.2 to 1.6 seconds as measured between live servers. **Leave it** at 10 unless your game makes many data store requests of its own (then raise [`budgetReserve`](#budgetreserve) first) or a player's progress between two saves is cheap to lose.

Under 10 seconds the renewals of a full server would take more than the 35 % of the writes a player brings that the library allows itself; over 30 seconds no test proves it yet. Servers of two periods may run side by side, during an update that changes it: each writes how long it holds in the record, and a server that waits for a record waits the longer of its own hold and the holder's.

### `debug`

Logs every step of the protocol (acquire, renewal, save, release, transfers) at the level `debug` through `report.log`, one line each, prefixed `[kura]`. **Turn it on** to see why a load waits or a save fails. `store.setDebug(on)` switches it live on one server.

### `freshReadBeforeWrite`

Reads the key without the cache before every write that may commit, which adds one read per save. It is off because a commit made from a cached value is refused and run again by the service, as measured on live servers. **Leave it off** unless you have a reason to distrust that.

### `rollout`

How a new serializer entry or a new migration step reaches the stored data. `"atOnce"`, the default, writes every slice with the last entry of its serializer list and at the last step of its migration list from the first save of the new build. A server of the build before it then refuses those records with `NewerData` before it takes the lock, so nothing is written over, but a player it sends away cannot play there until it is updated. `"twoStep"` needs the switches module: each slice is written in the newest pair of versions whose switch `schema.<slice>.serializer<c>.v<m>` is on, through the `down` of the steps above it, so the build before reads every record until a tool switches on the pairs of the new one ([Deploying a format change](../guides/deploying-a-format-change.md)). **Leave `atOnce`** before release, when outdated data is wiped anyway; **turn `twoStep` on** for release.

### `freezeValues`

Every value the library hands out is deep-frozen, so a change in place raises `attempt to modify a readonly table` instead of being lost silently. It costs under 2% of the check every edit already pays. **Turn it off** for one slice, in production only, after measuring that it matters.

### `detectYields`

Runs each function of the game (operations, edits, validators, serializers, valuables, migrations, listeners) in a coroutine made for the call, so a yield refuses the call with `Yielded`. **Leave it on**: without it, a yield inside an operation lets other code run in the middle of a change. The grant of a purchase is checked whatever this option says.

### `strictUpdates`

A plain `update` that lowers a declared total, or drops a unique item, **raises** in the caller. Off, in production, it is applied, counted (`update.loweredTotal`) and not refused, because refusing it there would turn a missed test into a broken game. **Turn it on** if your game would rather fail the call. It also makes the defects a module finds (a gift whose credit differs from its debit, a drop that moves value) errors in the report.

### `doubleRun`

Runs each operation and edit twice on the same input and compares. A difference (a clock, a random number, state from outside) raises in Studio and tests, and is reported on a live server, where the first run is kept. **Turn it on** in production to find an impurity that only shows with real players; it doubles the cost of every write.

### `replayCheck`

At each save, runs again what was applied since the last one, on the value saved then, and reports the first write that differs. It reports and never stops the save, in Studio too. After 512 writes between two saves the check of that save is skipped, with a warning. **Turn it on** in production together with `doubleRun`.

### `validateEveryWrite`

Checks each new value of a slice whole on its stored form, with its depth and the path of what is wrong, instead of on its new tables only. A serializer that writes a form a data store refuses is then found at the edit that caused it. The load and the save validate the stored form whatever this says. **Turn it on** in production while a new serializer is young.

### `viewSeconds`

How long a view (`viewAsync`) is answered from the memory of this server, for every caller, before the next call reads the key again. **Raise it** for a page that many players open on one record, such as a leaderboard of profile cards; a view may be that much older than the record.

### `viewEntries`

How many records the views of this server keep at most; past it, the record read longest ago leaves first.

### `viewReadsPerMinute`

How many reads the views of this server send in a minute at most. A view past it is refused with `Limited`. Views are refused too, whatever this says, when the server's read budget is down to what its loads need: a view never delays a load.

### `storage`

Where the records of this instance live, chosen once when the instance is made and never changed afterwards.

- `"auto"`: Roblox's data stores. In Studio the instance first makes one probing read; when its error says Studio has no access to the data stores (API access off, or a place never published), the instance uses **memory stores** for the life of the server, and says so once: a warning that names the cause, the answer of `store.storage()`, and an event `storage` of the log at the level `info`. A throttle or an outage in Studio is no reason: the data stores stay. On a live server nothing is probed.
- `"roblox"`: Roblox's data stores, whatever Studio says. Without access a load then fails as it would in an outage.
- `"memory"`: memory stores, in-process tables, in Studio and tests: **every Play starts from the defaults**, and nothing is kept when the server stops. On a live server it raises when the instance is made.
- `"readOnly"`: the real records, loaded from Roblox's data stores, and **nothing ever written** there: no hold taken, no save, no release. A record a live server holds loads at once, without asking that server for it. Changes live in memory and are dropped when the server stops. For a Studio session that looks at live data, or a test that must not touch it. On a live server it raises when the instance is made, as `"memory"` does: the players' changes would be lost.

```text
memory stores in use (Studio API access is off): nothing is saved to Roblox's data stores, and the data of this server lasts until it stops
read-only storage (storage = "readOnly"): records are read from Roblox's data stores and never written, and the changes of this server last until it stops
```

Memory stores start empty at every server start, and two instances of one server share them. **Leave it** at `"auto"`, and turn Studio access on (Game Settings, Security) when a test must keep data between sessions.

## What is not an option

These fields describe a declaration; they are not trade-offs.

| Where | Fields |
|---|---|
| instance | `storeName` (required), `storeNames`, `testers`, `acknowledgedReset`, `kinds`, `services` |
| slice | `key` and `default` (required), `studio`, `validate`, `migrations`, `serializer`, `kind`, `valuables`, `reconcile` |
| operation, action | `name` and `run` (required), `category`, `once`, `marker` |

- `storeName` is the name of the data store of the instance, used as is: its records live in the store of that name, and every other store of the instance derives from it, `<storeName>.world`, `<storeName>.quarantine`, `<storeName>.own.u<userId>` for slots and member records, `<storeName>.decisions` for trades. It holds letters, digits, underscores and dashes, and `createStore` refuses it when any name derived from it would not fit in the 50 characters of a data store name, and says which name and which option to shorten (see `storeNames`). A new name starts every record from its default: that is how a game resets its data before release.
  **Studio is the game's choice.** The library adds no suffix and refuses nothing in Studio: a game that keeps Studio apart from its live data says so in the name, `storeName = if RunService:IsStudio() then "PlayerData-studio" else "PlayerData"`. Deployments in separate experiences never share a store; deployments that share one experience give each its own name.
- `storeNames` names the stores the library derives from `storeName`, when the defaults are too long or not to your taste. Kura creates, beside the main store:

    | Entry | Default | What it holds |
    |---|---|---|
    | `world` | `<storeName>.world` | The records of worlds (an id that is a string). |
    | `quarantine` | `<storeName>.quarantine` | A copy of each record a load refused as corrupt, kept for an operator to read and repair; the record itself is never touched. |
    | `own` | `<storeName>.own` | The start of the store of one player's slots and member records, `<own>[.t<tester>].u<userId>`, so one erasure template names them all. Only with `kinds`. |

    Each entry is the full name, used as is, with the characters of `storeName`: `storeNames = { world = "PD-w", quarantine = "PD-q", own = "PD-o" }`, one or two characters if you like. An entry left out keeps its default. Two stores may not share a name, nor take `storeName`. `createStore` checks every name in its longest form: the `own` store with your longest tester name and a twelve-digit user id. **A chosen name does not follow `storeName`**: if your Studio uses another `storeName`, give its derived stores other names too, `storeNames = if isStudio then { quarantine = "PDs-q" } else { quarantine = "PD-q" }`, or Studio copies land beside the live ones. A module's own store is named in the module's settings (`storeName` of [switches](../modules/audit-and-switches.md), [trades](../modules/trades.md) and [shared kinds](../modules/shared.md)).
- `testers` isolates players by configuration, by user id: `{ [1234567890] = { tester = "qa" } }` gives that player another profile under the same id, in the same store, on a live server as in Studio. No code change.
- `acknowledgedReset` states a reset on a live server: a string, the new `storeName`. The library keeps the store names a game has used in a manifest (the fixed store `kura.manifest`), for live servers, Studio and tests apart; on a live server, a `storeName` the manifest does not list while it lists others fails the start in `bindPlayersAsync` until `acknowledgedReset` names it. Studio and tests report the new name and go on. A second store of the same game (a settings store beside the players' one, a store per place) is a new name too: its first live start names it in `acknowledgedReset`, and `acknowledgedReset = storeName` states that every name the expression gives is wanted.
- `reconcile = true` on a slice fills, at each load, the fields its stored value lacks inside nested tables too, from the default, as ProfileStore's `Reconcile`. Without it, only a missing top-level field gets a copy of its default. For a record such as `settings` that gains a field later; never for a table of owned items, which a deep fill gives back after the player sold one ([Adding a field](../guides/migrations.md#adding-a-field-needs-nothing)).
- `kinds` declares the records a player has beside the profile: `{ slot = { maxSlots = 5 }, member = { maxRecords = 50 } }`, each bound with that default. A slice says which kind holds it with `kind = "slot"` or `kind = "member"`; a slice with no `kind` is held by profiles and world records. See [Several records per player](api.md#several-records-per-player).
- `services` are the ports the instance runs on: its data stores, clocks, tasks, players and reports. Absent, which is what a game writes, the library builds them over the Roblox engine the script runs on. A spec in Lune, where there is no engine, passes a memory world's (`services = world.server("server-a")`, [Studio and testing](../guides/studio-and-testing.md)); without them `createStore` raises ``no Roblox engine here: pass `services` ``. A game that wants its own sinks for errors, events and counters passes `Kura.createRobloxServices({ fail = ..., log = ..., count = ... })` ([API](api.md#the-core)). `bindPlayersAsync` and the modules use the services of the instance; a game that needs them itself (the ports of the switches or the audit) reads `store.host.services`.

Each module takes its own settings in its `create` call: see [receipts](../modules/receipts.md), [transfers](../modules/transfers.md), [trades](../modules/trades.md), [audit and switches](../modules/audit-and-switches.md) and [player text](../modules/player-text.md).

### `unknownSlices`

What a load does with a record that holds a slice this build does not declare, live or retired.

- `"keep"`: the record loads as it is and the next save keeps the key. A build never touches what it does not know.
- `"refuse"`: the load answers `UnknownKeys` before the lock is taken, nothing is written (not even a release request), and `bindPlayersAsync` sends the player away like any failed load. The circuit breaker counts it. The zones of the modules are not slices, and a slice renamed by a move (`retiredSlice`) is declared, so neither is unknown.

**Turn it on** to find a slice removed by mistake, or a record another build wrote, in Studio and in your specs first. With places published apart, or a deployment in two steps, a refusing build turns away the records a newer build wrote: that is what the option asks for ([Deploying a format change](../guides/deploying-a-format-change.md#refusing-what-the-build-does-not-declare)).

**A closed shape for one slice** is not an option: the type says which fields a slice has, but types are erased at run time, so a game that wants to refuse a stored value with a field it does not know gives that slice a strict `validate` ([A strict shape for a slice](../guides/recipes.md#a-strict-shape-for-a-slice)). A load whose slice fails its `validate` is refused as `Corrupt` or `MigrationFailed`, never reset.

### `freshOnJoin`

A player who joins starts from the defaults of every slice, and keeps what they do across teleports between the game's servers. For a test place that shares the store of the live places: `freshOnJoin = game.PlaceId == DEV_PLACE_ID`.

- **A join clears the record in the key**: the load that takes the player's profile writes it with no slice, so what they had there before is gone (the versions Roblox keeps of the key still hold it). Turn it on only where that is wanted.
- **A teleport keeps everything**: the write of a teleport through `teleportAsync` marks the record, and the destination's load keeps it as it is. A teleport that fails after its release loads the data again on this server, with everything.
- **A slot or a member record follows the profile** this server holds: cleared at its first load in a visit, kept after a teleport of that visit. Loaded with no profile held here, it is kept.
- The zones of the modules (purchases granted, transfers, trades, orders) are not slices and stay. A tool's load (`"quiet"` mode) and a world record are never cleared. Refused with `mode = "unlocked"`.

## Options of a shared kind

`Shared.create(store, definition)` ([shared data](../modules/shared.md)) takes its own options, next to `kind` and `default`. An unknown field raises at the call.

| Option | Default | What it bounds |
|---|---|---|
| `maxBytes` | 100000 | The size of the shared value. An operation that would pass it is refused inside the write with `TooLarge`. |
| `maxWriters` | 1000 | The writers whose log a key keeps. The one silent longest is forgotten first; an operation of a forgotten writer that may have landed answers `Unresolved`. |
| `flushSeconds` | 6 | The least time between two writes of one key by one server: every operation that waited goes in the next one. |
| `readSeconds` | 30 | How long `readAsync` answers from what this server saw before it reads the key again. |
| `maxPending` | 200 | Operations of `apply` waiting for one key on one server. Past it, `apply` answers `Limited`. |
| `maxIntents` | 20 | Intents of `applyFor` waiting in one record for one kind. Past it, `applyFor` answers `Limited`. |
