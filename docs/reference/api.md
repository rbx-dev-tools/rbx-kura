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
| `validateEveryWrite` | Check each new value of a slice whole on its stored form, with its depth and the path of what is wrong, instead of on its new tables only: a codec that writes a form a data store refuses is found at the edit that caused it. Off by default; always on in Studio and tests. A slice may set its own. The load and the save validate the stored form whatever this says. |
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
| `loadAsync(id, cancelled?, mode?)` | yes | Loads a record and answers its session. `mode` is `"ask"` (the default: a holder is asked for the record) or `"quiet"`, the load of a tool: nothing is asked of a holder, the record is taken only when nobody holds it or its holder stayed still for a whole lease, and a holder that lives answers `Held`. |
| `teleportAsync(id, send, cancelled?)` | yes | Saves and releases the record in one write, then calls `send`, the game's call to `TeleportService`, only when that write is `Saved`. When the teleport does not happen the reason says why (`SaveFailed`, `SaveUnknown`, `NotOwned`, `SendFailed`, `ReloadFailed`) and the player keeps a session here, the same one or the record loaded again. |
| `sessionOf(id)` | no | The session this server holds for an id, or `nil`. |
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
| `NotLoaded` | No session of this server holds the record. |
| `Releasing` | The session is being released, or a teleport of it is under way. |
| `Closing` | The server is shutting down. |
| `Refused` | The edit or the operation returned `nil`; `detail` is its result. |
| `Frozen` | Value would leave, and exits are closed ([Freeze of value](../concepts/freeze.md)). |
| `Busy` | A transaction reserves the slice: nothing changes it until the transaction is decided. Try again. |
| `Closed` | A switch or a plug-in closes the exits or the channel. |
| `Limited` | A rate limit (the `rateLimit` plug-in, or an `allow` hook of the game). |
| `Invalid` | The new value does not pass the validator of the slice, or is not one a data store accepts. |
| `TooLarge` | The slice would exceed its `maxBytes`. |
| `Duplicate` | The `once` id of the operation was applied already. |
| `SeveralRecords` | `applyAll` was given steps of more than one record. |
| `Raised` | Game code raised (an operation, an edit); `detail` is the `Failure`: `kind`, `message`, `traceback`. |
| `Yielded` | Game code yielded where it must not (an operation, an edit, a validator, a codec, a total, a migration); nothing changed, and `detail` names the function by its stack. |
| `UnknownOperation` | A module was asked to apply a name this build does not declare (`host.apply`, `host.steps`). |
| `PluginFailed` | The `changeBlocked` of a plug-in raised or yielded: the change is refused, and the error reported. |
| `NotReserved` | `host.steps` was asked for decided steps on a slice their plug-in does not reserve. |
| `Cancelled` | The load was given up: its caller cancelled it, or a newer load of the record replaced it. |
| `Timeout` | The load did not get the record in time. |
| `Corrupt` | The record, or a slice of it, cannot be read: its stored form is one a data store refuses, it does not decode, or it does not pass its validator. The slice is named; nothing is reset. |
| `NewerData` | The record lists a migration this build does not know: a newer build wrote it. |
| `MigrationFailed` | A migration of a slice or of the record raised, or produced a value its validator refuses, or changed a total it did not declare. |
| `Erased` | The record was erased. |
| `Unresolved` | A plug-in could not settle what the record held (a transaction whose decision cannot be read); also the answer of a transaction whose outcome is not known yet. |
| `OtherMode` | The record belongs to an instance of another mode: an `unlocked` instance never takes a record of the session mode. |
| `Held` | A quiet load found a holder that lives, or a session of this server on the record. |
| `SaveFailed` | Teleport: the write that saves and releases did not land. The session goes on. |
| `SaveUnknown` | Teleport: that write may have landed. The profile is read-only until the next write tells. |
| `NotOwned` | Teleport: another server took the record meanwhile. The session is over. |
| `SendFailed` | Teleport: saved and released, then `send` raised (`detail` is its error); the record was loaded again here. |
| `ReloadFailed` | Teleport: the same, and the record could not be loaded again; `sessionLost` announced it. |
| `SameRecord` | Transfers: the sender and the target are one record. |
| `NoTarget` | Transfers: the target cannot be named or placed. |
| `OutboxFull` | Transfers: too many entries wait in the outbox of the sender. |
| `SessionEnded` | Transfers and drops: the session ended before the entry was durable. |
| `AlreadyDropped` | Drops: the item is on the ground already. |
| `NotOnGround` | Drops: the item is no longer on the ground. |
| `Aborted` | Transactions: the transaction was aborted and nothing changed; `detail` says why. |

`Reason` is one closed union of every reason of the core and the modules (`PlayerDataTypes.Reason`): a match on `result.reason` ends with `exhaustiveMatch`, so a reason added to the library is an error of the game's analysis, not a blank message in production. Match on `result.reason`, never on the table: the old solver narrows a tag only.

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

## Planned calls (version 8)

!!! note "Planned, not built"
    Everything in this section is planned by version 8 of the [requirements](../requirements.md) and designed in [section 29 of the design](../design.md#29-version-8-what-games-need). None of it exists in the code yet, and names may change before it does. Each row loses this mark when its work item lands.

| Planned call or option | Yields | What it will do |
|---|---|---|
| `viewAsync(id)` | yes, unless the record is held here | Reads a record with no session (A16): one read, never a write. Answers a `View`: `exists`, `held` (another server holds it, and this is its last saved state), `read(slice)`, `times`. Kept 30 seconds per server; refused with `Limited` when the read budget is low. Nothing that moves value may rest on a view. |
| `storage` (configuration) and `storage()` | no | `"auto"` (the default), `"roblox"` or `"memory"` (A17). In Studio with no access to the data stores, `auto` selects memory stores for the life of the server and says so in one warning; `storage()` answers `"roblox"` or `"memory"`. Never a fallback on a live server. |
| `edit(id, slice, edit)` | no | Builds an update step for `applyAll` (A18), beside `step`: plain updates and operations on several slices of one record, all or nothing. `Step` becomes a union tagged by `kind`: `"operation"` or `"update"`. |
| `timesOf(id)` | no | The times of a held record by the clock of the data store service (A19): `created`, `lastOwnerWrite`, `loaded`, `sessions` and `awaySeconds`, which is `nil` when the record cannot say (a first session, a last session by an older build). Over by one renewal period at most after a crash. |
| `unknownSlices`, `unknownFields` (configuration; a slice may set `unknownFields`) | | `"keep"` (the default) or `"refuse"` (A20): a record that holds a slice or a field this build does not declare refuses the load with `UnknownKeys`, before anything is written. |
| `kinds` (configuration), `slice({ kind = ... })` | no | Declares the kinds of records a player has beside the profile (N7): `slot` (a save slot) and `member` (the player's record inside a world), each with its bound and its renewal period. |
| `idOf(subject)`, `subjectOf(id)` | no | The id of a record from its subject, and back: `{ kind = "player", userId }`, `{ kind = "world", id }`, `{ kind = "slot", userId, slot }`, `{ kind = "member", userId, world }`. A number stays a player and a plain string a world. |
| `createRecordAsync(id)` | yes | Creates a slot or a member record in two steps (N8): the entry in the index of the profile is saved first, then the record is created and loaded. Answers its session. |
| `listRecords(userId)` | no | The slots and worlds of a player whose profile is held here, from the index, each with its state: `creating`, `ready` or `deleting`. |
| `deleteRecordAsync(id)` | yes | Deletes a slot or a member record: marked in the index, fenced, then removed. Refused with `Busy` while value is in flight, with `Held` while another server lives on it. |
| `loadAsync(id)` on a slot or a member record | yes | As today, with a session of its own per record. Needs the profile of its player held on this server and a `ready` entry in the index. |
| `createImport(playerData, options)` (module `import`) | | Imports a player's data from ProfileStore, DocumentService or Lapis at the first load (S7), once, handing the game's function the old data and its schema version, `fromVersion`. |

Planned reasons: `UnknownKeys` (A20), `WrongKind` (a slice of another kind than the record's), `NotListed` (a slot or a member record the index does not list as ready), `TooMany` (the bound of a kind).

## Testing in Lune

The library ships its simulated services to games, so a game can test its own operations under failures: `src/testing` gives several servers over one set of stores and one clock, with servers that stop or freeze and `failNext` to make the next call to a key fail before or after it lands. This part of the API will be documented with the first published release.
