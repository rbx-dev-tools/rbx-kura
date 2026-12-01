# API reference

The public API of version 0.1.0, as a game uses it from the one entry `require(ServerStorage.PlayerData)`. The types in `src/PlayerDataTypes.luau` and `src/ResultTypes.luau` are the authority; [Getting started](../getting-started.md) shows every call in one game file that the specs run.

## The package

| Export | What it is |
|---|---|
| `createPlayerData(services, config)` | Builds an instance: the registry of slices and operations, the sessions of this server, the plug-ins. A game makes one. |
| `createRobloxServices(engine, options?)` | The services over the real engine. The game passes `{ game, task, Instance, Enum, warn }` (`Enum` is what lets the library read the request budget); the library names no Roblox global, so the same code runs in Lune. |
| `bindPlayers(playerData, services, messages)` | The default link between players and sessions: load on arrival, release on departure, send away on a failed load or a lost session. It also loads the record again on `TeleportInitFailed`, and releases a record the library loaded again for a player who left meanwhile. Checks the manifest of store names first (N5), and yields while it does. |
| `buildName`, `parseName` | The one place an id becomes a store name and a key, and its inverse. |
| `perItem(items, count)` | The measure of a total summed over the items of a list, for `slice.total`: each frozen item keeps what it adds, so an operation counts only the items it made. |
| `exhaustiveMatch(reason)` | Ends a match on `result.reason`: a reason the match does not handle is an error of the analysis, under both solvers. |
| `createReceipts(playerData, config?)` | [Receipts](../modules/receipts.md): developer products, the purchase id and the grant in one write. |
| `createGamePasses(playerData, config)` | [Game passes](../modules/game-passes.md): a permanent good granted once, only on a pass that was bought; a free trial unlocks for its session only. |
| `createInbox(playerData, config?)` | [Transfers](../modules/transfers.md): gifts and every other move of value from one record to another. |
| `createDrops(playerData, inbox, config?)` | [Dropped items](../modules/transfers.md#dropped-items), built on the inbox. |
| `createTransactions(playerData.host, config)` | [Trades](../modules/trades.md) between records this server holds, all or nothing. |
| `createSwitches(playerData, ports, config?)` | [Switches](../modules/audit-and-switches.md#switches): features turned off live. |
| `createAudit(playerData, ports, sink, config?)`, `createAnalyticsSink(analytics, config?)` | [Audit events](../modules/audit-and-switches.md#audit-events): one event per operation applied, handed to a sink in batches. |
| `createPlayerText(playerData, config)`, `createRobloxTextFilter(textService, contexts)` | [Player text](../modules/player-text.md): stored raw, filtered at display. |
| `codecs` | Codecs of Roblox datatypes and their combinators (`record`, `array`, `map`, `compact`), for the `codec` of a slice ([values](../values.md)). |
| `readPages(list, wait, draw)` | Every page of a data store listing (`ListKeysAsync`, `ListVersionsAsync`), with a retry per page: `list` makes the first request, `wait` and `draw` are `services.tasks.wait` and `services.random.next`. Answers `{ items, complete, failure? }`: what was read, and the error of a page that failed every try. Yields. |
| `erasurePatterns(manifest, testers?)` | The key patterns to declare for Roblox's automatic erasure (N6): from the value of the manifest key (`<game>.manifest`, key `manifest`), every players' store of every environment and data version, with `u{UserId}` and `u{UserId}.t<tester>` for each tester name given. |
| `generateErasureTemplates(manifest, testers?)` | Every template to declare for Roblox's automatic erasure (N6): the key templates of `erasurePatterns`, and one data store template per store of players, `<game>.own.<env>.v<n>.u{UserId}` (and `.t<tester>` before the user id for each tester name), which names the store of every slot and member record of a player. Raises past the 100 templates an experience may declare. |
| `reconcileRecords(index, keys)` | The repair tool of N8: the keys a listing of a player's own store found (`readPages` over `ListKeysAsync`) against the index of the profile as stored. Answers `{ unlisted, missing }`: keys no entry names, and `ready` entries with no key. Writes nothing. |
| `sweepOutbox`, `sweepTransactions`, `mapEconomyEvents` | For tools: what an outbox left behind delivered (T3), orphan transactions cleared (T6), and the economy events one audit event stands for (I5). |

Types are exported with it: `PlayerData`, `Config`, `Slice<T>`, `Operation<A, R>`, `Result<R>`, `Reason`, `Pending<R>`, `SaveOutcome`, `Session`, the definitions, and what each module returns (`Receipts`, `ReceiptInfo`, `Inbox`, `Transfer`, `Transactions`, `Switches`, `Drops`, `PlayerText`, `Audit`).

A second entry, `testing` (`require(PlayerData.testing)` in a game, `src/testing` in Lune), is never loaded by the main one:

| Export | What it is |
|---|---|
| `createMemoryWorld()` | One simulated experience for the game's own specs: `server(jobId)` gives the services of one more server over shared stores and one clock; `advance`, `failNext(op, key, "before" \| "after")`, `stop`, `freeze`, `thaw`, `setOutage`, `close`, and what the servers reported (`warnings`, `failures`, `counts`, `logs`). |
| `checkDeclarations(declare)` | Runs the declarations of the game on a test instance and raises on a collision, naming both declarations. |

## Configuration

| Field | Meaning |
|---|---|
| `game` | A short prefix chosen by the game, used in store names. |
| `dataVersion` | The version of the data. Before release, changing it starts every player from empty data (a reset, stated). |
| `environment` | `"production"`, `"staging"`, `"test"` or `"studio"`; decided from the context when absent. Studio never touches production. |
| `place`, `testRun` | Data kept per place, and the stores of one integration run: each adds a part to the store names. |
| `testers` | Players isolated by configuration (N4), by user id: `{ [1234567890] = { tester = "fresh" } }` gives that player another profile under the same id, `{ dataVersion = 2 }` a fresh data version, both together both. No code change. |
| `acknowledgedReset` | States a reset in production (N5): the data version whose new store names the manifest may list while it lists others. Without it, `bindPlayers` fails the start when the names changed. |
| `kinds` | The kinds of records a player has beside the profile (N7): `{ slot = { maxSlots = 5 }, member = { maxRecords = 50 } }`, each bound with that default. Absent: none, and no index nor members zone exists. Every record renews at the period of the profile ([Several records per player](#several-records-per-player)). A slice declares the kind that holds it with `kind`. |
| `mode` | `"session"` (the default: an owner, a lease, value protected) or `"unlocked"`, for data with no value such as settings: no owner and no lease; a save writes only the slices this server changed, and the last such write wins per slice. A change can be lost to another server's change of the same slice up to one renewal period after a server hop, and at a crash. Value never leaves (`canMoveValue` is false); a total or uniques declared on a slice, the modules that move value and a record of the session mode (`OtherMode`) are refused. |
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

Five notions: **slice**, **read**, **update**, **operation**, **observe**. The calls that take a function of a slice's data are on [the slice handle](#the-slice-handle).

| Call | Yields | What it does |
|---|---|---|
| `slice(definition)` | no | Declares a slice and returns its typed handle. `key` and `default` are required; `kind`, `studio`, `validate`, `migrations`, `codec`, and the options a slice may set, are optional. Totals and uniques are declared on the handle; left in the definition, they are refused. |
| `recordMigration(definition)` | no | Declares a migration that moves data between slices (rename, merge, split), after the slices it writes: `name`, `reads`, `writes`, `up`, and optionally `down`, `totals` and `loses` ([migrations](../design.md#242-record-migrations-s6)). Each migration of a slice may also declare a `validate`, run on its output before the next step. |
| `read(id, slice)` | no | The value in memory, or `nil` when no session is held. |
| `apply(id, operation, args)` | no | Runs an operation. |
| `step(id, operation, args)` and `applyAll(steps)` | no | Several operations on one record, all or nothing. |
| `canMoveValue(id)` | no | Whether value can move out of the record now: a state of this server's ownership (lease confirmed, last save `Saved`, not closing, no plug-in blocking), not a permission. Gameplay gains never need it. |
| `saveAsync(id)` | yes | Saves now, and answers the outcome. |
| `loadAsync(id, cancelled?, mode?)` | yes | Loads a record and answers its session. `mode` is `"ask"` (the default: a holder is asked for the record) or `"quiet"`, the load of a tool: nothing is asked of a holder, the record is taken only when nobody holds it or its holder stayed still for a whole lease, and a holder that lives answers `Held`. |
| `teleportAsync(id, send, cancelled?)` | yes | Saves and releases the record in one write, then calls `send`, the game's call to `TeleportService`, only when that write is `Saved`. When the teleport does not happen the reason says why (`Releasing`, `Busy`, `SaveFailed`, `SaveUnknown`, `NotOwned`, `SendFailed`, `ReloadFailed`) and the player keeps a session here, the same one or the record loaded again. |
| `sessionOf(id)` | no | The session this server holds for an id, or `nil`. |
| `releaseAsync(session)` | yes | Saves and releases a session. |
| `observe(bind)` | no | Calls `bind` for every held session, now and later; what it returns runs when the session ends. |
| `nameOf(id)` | no | The store and key of a record. |
| `checkManifestAsync()` | yes | Lists the store names of the instance in the manifest of the game (`<game>.manifest`) and answers `{ outcome, changed }`: `"Known"`, `"Added"`, `"Refused"` (production, names changed, no `acknowledgedReset`) or `"Unchecked"` (the store could not be reached). `bindPlayers` calls it first and fails on `"Refused"`. |
| `allow(hook)` | no | Asks `hook` before every operation and plain update of the game, and before the debits and restores of the modules (`request.origin`); a reason it returns refuses the call. Never asked about a credit or a purchase grant, which the core applies whatever the hooks say. Returns the function that removes it ([Writing a small module](../concepts/writing-a-module.md)). |
| `setDebug(on)` | no | Switches the `debug` events of the protocol on or off, live, on this server. |
| `createRecordAsync(id)`, `deleteRecordAsync(id)`, `listRecords(userId)`, `listMembers(worldId)`, `idOf`, `subjectOf` | | The records of a player beyond the profile: [Several records per player](#several-records-per-player). |

## The slice handle

What `slice` returns carries every call that takes a function of the slice's data. There the type of the data is known, so that function needs no annotation under either type solver ([design 9.4](../design.md#94-completion-and-type-errors-under-both-solvers)).

| Call | Yields | What it does |
|---|---|---|
| `total(name, measure)` | no | Declares a quantity that is value: lowering it is a move of value. Before the first load. A total summed over a list of items is measured with `perItem(items, count)`. |
| `uniques(list)` | no | Declares how the unique items held are listed: dropping one is a move of value. Once, before the first load. |
| `operation(definition)` | no | Declares a named operation: `name`, `run`, and optionally `category`, `once` and `writes`. Any other field is refused. |
| `update(id, edit)` | no | Replaces the value with what `edit` returns. An edit that returns `nil`, or the value it was given, changes nothing and fires nothing. |
| `changed(listener)` | no | Every change of the slice, with the new and old value and the operation's name. |
| `beforeSave(collect)` | no | Lets a feature hand over a value when a save takes its snapshot. |
| `key`, `default` | | The slice's key and default. |

## Several records per player

A game that sells save slots, or whose worlds keep something per player, declares the kinds it uses in `kinds` and the slices each kind holds (`slice({ key, default, kind = "slot" })`; a slice with no `kind` is held by profiles and world records, as before). A slot and a member record are records of their own, with their own session, lock and saves, stored in the player's own store `<game>.own.<env>.v<n>.u<userId>` under the key `s<slot>` or `w<world>`, which one data store template erases (`generateErasureTemplates`).

| Call | Yields | What it does |
|---|---|---|
| `listMembers(worldId)` | no | Every player with a record in a world held here, from its members: `{ userId, state }`, sorted by user id. A member is written before the record exists, so a player with a record is never missing; a `creating` member whose record never came leaves at a later load of the world. |
| `idOf(subject)`, `subjectOf(id)` | no | Between a subject and its id (see [the package](#the-package)). |

A crash at any step leaves an entry that says what was under way: the next load of the profile finishes it (a `creating` entry whose key exists becomes `ready`, one whose key does not leaves; a `deleting` entry is deleted again), and the next load of the world does the same for its members. Each record held renews at the period of the profile, 10 seconds: the lease is not written in the record, so a longer period for one kind would need every server to agree on it. With a profile and a slot per player, the renewals of a full server take 36.6 % of the write budget of the experience instead of 26 %, and the budget port lengthens each period to about 12.6 seconds to keep within it (scenario `fullServerSlotRenewals`).

## Results

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`. The reasons:

| Reason | When |
|---|---|
| `NotLoaded` | No session of this server holds the record. |
| `Releasing` | The session is being released, or a teleport of it is under way. From a teleport: a release was asked for meanwhile (the player left), and the player was not sent. |
| `Closing` | The server is shutting down, or released its records ahead of an announced restart. |
| `Refused` | The edit or the operation returned `nil`; `detail` is its result. |
| `NotConfirmed` | Value would move, and this server's ownership is not confirmed ([When value can move](../concepts/moving-value.md)). |
| `Busy` | A transaction reserves the slice: nothing changes it until the transaction is decided. Try again. From a teleport: a reserved slice still had something to collect after a few seconds, so nothing was written and the session goes on. |
| `Closed` | A switch or a plug-in blocks moves of value or the channel. |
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
| `WrongKind` | The slice belongs to another kind of record than the record's, or the id names a kind the instance does not declare. |
| `NotListed` | A slot or a member record the index of the profile does not list as `ready`. |
| `TooMany` | The player has as many records of that kind as `kinds` allows. |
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
| `canMoveValueChanged` | The answer of `canMoveValue` changed. |
| `sessionLost` | Another server holds the record; this session ended. |
| `released` | The session was released, with how: `Saved`, `Requested`, `NotOwned` or `Unknown`. |
| `applied` | An operation was applied, with its measured deltas. |

## Planned calls (version 8)

!!! note "Planned, not built"
    Everything in this section is planned by version 8 of the [requirements](../requirements.md) and designed in [section 29 of the design](../design.md#29-version-8-what-games-need). None of it exists in the code yet, and names may change before it does. Each row loses this mark when its work item lands.

| Planned call or option | Yields | What it will do |
|---|---|---|
| `viewAsync(id)` | yes, unless the record is held here | Reads a record with no session (A17): one read, never a write. Answers a `View`: `exists`, `held` (another server holds it, and this is its last saved state), `read(slice)`, `times`. Kept 30 seconds per server; refused with `Limited` when the read budget is low. Nothing that moves value may rest on a view. |
| `storage` (configuration) and `storage()` | no | `"auto"` (the default), `"roblox"` or `"memory"` (A18). In Studio with no access to the data stores, `auto` selects memory stores for the life of the server and says so in one warning; `storage()` answers `"roblox"` or `"memory"`. Never a fallback on a live server. |
| `edit(id, slice, edit)` | no | Builds an update step for `applyAll` (A19), beside `step`: plain updates and operations on several slices of one record, all or nothing. `Step` becomes a union tagged by `kind`: `"operation"` or `"update"`. |
| `timesOf(id)` | no | The times of a held record by the clock of the data store service (A20): `created`, `lastOwnerWrite`, `loaded`, `sessions` and `awaySeconds`, which is `nil` when the record cannot say (a first session, a last session by an older build). Over by one renewal period at most after a crash. |
| `unknownSlices`, `unknownFields` (configuration; a slice may set `unknownFields`) | | `"keep"` (the default) or `"refuse"` (A21): a record that holds a slice or a field this build does not declare refuses the load with `UnknownKeys`, before anything is written. |
| `idOf(subject)`, `subjectOf(id)` | no | The id of a record from its subject, and back: `{ kind = "player", userId }`, `{ kind = "world", id }`, `{ kind = "slot", userId, slot }`, `{ kind = "member", userId, world }`. A number stays a player and a plain string a world. |
| `createRecordAsync(id)` | yes | Creates a slot or a member record in two steps (N8): the entry in the index of the profile is saved first, then the record is created and loaded. Answers its session. |
| `listRecords(userId)` | no | The slots and worlds of a player whose profile is held here, from the index, each with its state: `creating`, `ready` or `deleting`. |
| `deleteRecordAsync(id)` | yes | Deletes a slot or a member record: marked in the index, fenced, then removed. Refused with `Busy` while value is in flight, with `Held` while another server lives on it. |
| `loadAsync(id)` on a slot or a member record | yes | As today, with a session of its own per record. Needs the profile of its player held on this server and a `ready` entry in the index. |
| `createImport(playerData, options)` (module `import`) | | Imports a player's data from ProfileStore, DocumentService or Lapis at the first load (S7), once, handing the game's function the old data and its schema version, `fromVersion`. |

Planned reason: `UnknownKeys` (A21).

## Testing in Lune

The library ships its simulated services to games, so a game tests its own operations under failures: the entry `testing` above, shown in [Getting started](../getting-started.md#13-test-your-game-in-lune).
