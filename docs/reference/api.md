# API reference

!!! warning "In progress"
    The API is still changing: work on the plug-in interface of the core and on transactions is under way. This page describes the shape of the API from the [design](../design.md#9-the-developer-api) and the code of today, without promising exact signatures. The types in `src/PlayerDataTypes.luau` are the authority until this page is generated from them.

## The package

| Export | What it is |
|---|---|
| `createPlayerData(services, config)` | Builds an instance: the registry of slices and operations, the sessions of this server, the plug-ins. A game makes one. |
| `createRobloxServices(engine, options?)` | The services over the real engine. The game passes `{ game, task, Instance, warn }`; the library names no Roblox global, so the same code runs in Lune. |
| `bindPlayers(playerData, services, messages)` | The default link between players and sessions: load on arrival, release on departure, send away on a failed load or a lost session. |
| `buildName`, `parseName` | The one place an id becomes a store name and a key, and its inverse. |
| `perItem(items, count)` | A total summed over the items of a list, for a slice's `totals`: each frozen item keeps what it adds, so an operation counts only the items it made. |
| `testing.checkDeclarations(declare)` | In the entry `testing` (`require(PlayerData.testing)` in a game, `src/testing` in Lune), which the main entry does not load: for a Lune spec of the game, runs its declarations on a test instance and raises on a collision, naming both declarations. |

Types are exported with it: `PlayerData`, `Config`, `Slice<T>`, `Operation<A, R>`, `Result<R>`, `SaveOutcome`, `Session` and the definitions.

## Configuration

| Field | Meaning |
|---|---|
| `game` | A short prefix chosen by the game, used in store names. |
| `dataVersion` | The version of the data. Before release, changing it starts every player from empty data (a reset, stated). |
| `environment` | `"production"`, `"staging"`, `"test"` or `"studio"`; decided from the context when absent. Studio never touches production. |
| `mode` | `"session"` (the default: an owner, a lease, value protected) or `"unlocked"`, for data with no value such as settings: no owner and no lease; a save writes only the slices this server changed, and the last such write wins per slice. A change can be lost to another server's change of the same slice up to one renewal period after a server hop, and at a crash. Value never leaves (`exitsOpen` is false); a slice with `totals` or `uniques`, the modules that move value and a record of the session mode (`OtherMode`) are refused. |
| `freezeValues` | Deep-freeze every value handed out. On by default; always on in Studio and tests. A slice may turn it off for itself, in production only. |
| `writes` | What `run` and `edit` get: `"copy"` (the default), a private deep copy they may change in place and return, whose untouched tables keep their identity; or `"clone"`, the frozen value, cloned along the path that changes. A slice or an operation may set its own. In Studio a copy-mode write over about 1 ms warns once per slice. |
| `doubleRun` | Run each operation and edit twice on the same input and compare; a difference names the function and the first path. Off by default; always on in Studio and tests, where a difference raises. A slice may set its own. |
| `replayCheck` | At each save, run again what was applied since the last one, on the value saved then, and report the first write that differs. Off by default; always on in Studio and tests. A slice may set its own. |
| `detectYields` | Run game code in a coroutine made for the call: a yield refuses the call with `Yielded`. On by default; always on in Studio and tests. |
| `strictUpdates` | Refuse a plain update that lowers a total, with an error. Off by default; always on in Studio and tests. |
| `freshReadBeforeWrite` | Read the key without the cache before every write that may commit. Off by default. |
| `maxBytes` | The size limit of a slice that sets none. A slice may set its own. |
| `refuseBuffers` | Refuse a buffer in the stored value of a slice. Off by default. A slice may set its own. |
| `debug` | Log every step of the protocol at the level `debug` through `report.log`. Off by default; `setDebug` switches it live. |

An unknown name, in the configuration or in a declaration, raises with the names that are known, so a typo never keeps a default silently. In Studio and under the test world, an option that turns a development check off is ignored, with one warning.

## The instance

Five notions: **slice**, **read**, **update**, **operation**, **observe**.

| Call | Yields | What it does |
|---|---|---|
| `slice(definition)` | no | Declares a slice and returns its typed handle. `key` and `default` are required; `studio`, `validate`, `totals`, `uniques`, `migrations`, `codec`, and the options a slice may set, are optional. A total summed over a list of items is declared with `perItem(items, count)`, which counts only the items new since the last value. |
| `operation(definition)` | no | Declares a named operation: `name`, `slice`, `run`, and optionally `category`, `once` and `writes`. |
| `recordMigration(definition)` | no | Declares a migration that moves data between slices (rename, merge, split), after the slices it writes: `name`, `reads`, `writes`, `up`, and optionally `down`, `totals` and `loses` ([migrations](../design.md#242-record-migrations-s6)). Each migration of a slice may also declare a `validate`, run on its output before the next step. |
| `read(id, slice)` | no | The value in memory, or `nil` when no session is held. |
| `update(id, slice, edit)` | no | Replaces the value with what `edit` returns. An edit that returns the value it was given changes nothing and fires nothing. |
| `apply(id, operation, args)` | no | Runs an operation. |
| `step(id, operation, args)` and `applyAll(steps)` | no | Several operations on one record, all or nothing. |
| `exitsOpen(id)` | no | Whether value may leave the record now. |
| `saveAsync(id)` | yes | Saves now, and answers the outcome. |
| `loadAsync(id, cancelled?)` | yes | Loads a record and answers its session. |
| `releaseAsync(session)` | yes | Saves and releases a session. |
| `observe(bind)` | no | Calls `bind` for every held session, now and later; what it returns runs when the session ends. |
| `changed(slice, listener)` | no | Every change of a slice, with the new and old value and the operation's name. |
| `beforeSave(slice, collect)` | no | Lets a feature hand over a value when a save takes its snapshot. |
| `nameOf(id)` | no | The store and key of a record. |
| `allow(hook)` | no | Asks `hook` before every operation and plain update of the game, and before the debits and restores of the modules (`request.origin`); a reason it returns refuses the call. Never asked about a credit or a purchase grant, which the core applies whatever the hooks say. Returns the function that removes it ([Writing a small module](../concepts/writing-a-module.md)). |
| `setDebug(on)` | no | Switches the `debug` events of the protocol on or off, live, on this server. |

## Results

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`. The reasons:

| Reason | When |
|---|---|
| `NotLoaded` | No session is held for this id. |
| `Refused` | The operation returned `nil`; `detail` is its result. |
| `Frozen` | Value would leave, and exits are closed ([Freeze of value](../concepts/freeze.md)). |
| `Closing` | The server is shutting down. |
| `Releasing` | The session is being released. |
| `Invalid` | The new value does not pass the slice's validator, or is not storable. |
| `TooLarge` | The slice would exceed its `maxBytes`. |
| `SeveralRecords` | `applyAll` was given steps of more than one record. |
| `Raised` | Game code raised (an operation, an edit); `detail` is the error with its traceback. |
| `Yielded` | Game code yielded where it must not (an operation, an edit, a validator, a codec, a total, a migration); nothing changed, and `detail` names the function by its stack. |
| `Busy`, `Closed`, `Duplicate`, `Limited` | From modules and hooks: a slice reserved by a trade, a switch off, a `once` id already applied, a rate limit. |
| others | `Reason` is one closed union of every reason of the core and the modules, so a match on `result.reason` can end with `exhaustiveMatch`. |

## Save outcomes

`Saved`, `NotOwned`, `Failed`, `Unknown`. See [Sessions and the lease](../concepts/sessions.md#saves-and-renewals-are-one-write).

## Signals

On `playerData.signals`, each with `connect(listener)` returning a cleanup:

| Signal | Fires when |
|---|---|
| `loaded` | A session is held, after every plug-in finished its load work. |
| `saved` | A save ended, with its outcome and revision. |
| `saveResolved` | An `Unknown` save was settled by a later write. |
| `exitsChanged` | The answer of `exitsOpen` changed. |
| `sessionLost` | Another server holds the record; this session ended. |
| `released` | The session was released, with how: `Saved`, `Requested`, `NotOwned` or `Unknown`. |
| `applied` | An operation was applied, with its measured deltas. |

## Testing in Lune

The library ships its simulated services to games, so a game can test its own operations under failures: `src/testing` gives several servers over one set of stores and one clock, with servers that stop or freeze and `failNext` to make the next call to a key fail before or after it lands. This part of the API will be documented with the first published release.
