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

Types are exported with it: `PlayerData`, `Config`, `Slice<T>`, `Operation<A, R>`, `Result<R>`, `SaveOutcome`, `Session` and the definitions.

## Configuration

| Field | Meaning |
|---|---|
| `game` | A short prefix chosen by the game, used in store names. |
| `dataVersion` | The version of the data. Before release, changing it starts every player from empty data (a reset, stated). |
| `environment` | `"production"`, `"staging"`, `"test"` or `"studio"`; decided from the context when absent. Studio never touches production. |
| `freezeValues` | Deep-freeze every value handed out. On in Studio by default. |
| `strictUpdates` | Refuse a plain update that lowers a total. On in Studio by default. |

## The instance

Five notions: **slice**, **read**, **update**, **operation**, **observe**.

| Call | Yields | What it does |
|---|---|---|
| `slice(definition)` | no | Declares a slice and returns its typed handle. `key` and `default` are required; `studio`, `validate`, `totals`, `uniques`, `migrations`, `codec` and `maxBytes` are optional. |
| `operation(definition)` | no | Declares a named operation: `name`, `slice`, `run`, and optionally `category` and `once`. |
| `recordMigration(definition)` | no | Declares a migration that moves data between slices (rename, merge, split), after the slices it writes: `name`, `reads`, `writes`, `up`, and optionally `down`, `totals` and `loses` ([migrations](../design.md#242-record-migrations-s6)). Each migration of a slice may also declare a `validate`, run on its output before the next step. |
| `read(id, slice)` | no | The value in memory, or `nil` when no session is held. |
| `update(id, slice, edit)` | no | Replaces the value with what `edit` returns. |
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
| `Busy`, `Closed`, `Duplicate`, `Limited` | From modules: a slice reserved by a trade, a switch off, a `once` id already applied, a rate limit. |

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
