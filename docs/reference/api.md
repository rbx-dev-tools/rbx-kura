# API reference

The public API of version 0.1.0, as a game uses it from the entry of the core, `require(ServerStorage.Packages.Kura)`, and the entry of each module it installed ([Installation](../installation.md)). The types in `src/KuraTypes.luau` and `src/ResultTypes.luau` are the authority; [Getting started](../getting-started.md) builds a game with them step by step, and [the example game](../guides/example-game.md) puts the same game in one module the specs run.

## The core

| Export | What it is |
|---|---|
| `createStore(options)` | Builds an instance: the registry of slices and operations, the sessions of this server, the plug-ins. A game makes one. On Roblox the library finds the engine itself; [`services`](options.md#what-is-not-an-option) in the options gives it other services (a memory world's in a spec). |
| `createRobloxServices(options?)` | The services over the engine the script runs on, which `createStore` builds itself when given none. A game calls it only to hand over its own sinks, and gives the result as `services`. In Lune, where there is no engine, it raises. |
| `bindPlayers(store, messages?)` | The default link between players and sessions, over the services of the instance: load on arrival, release on departure, send away on a failed load or a lost session, with `messages.loadFailed` and `messages.sessionLost` (a default text each when absent). |
| `buildName`, `parseName` | The one place an id becomes a store name and a key, and its inverse. |
| `perItem(items, count)` | The measure of a total summed over the items of a list, for `slice.total`: each frozen item keeps what it adds, so an operation counts only the items it made. |
| `idOf(subject)`, `subjectOf(id)` | The id of a record from its subject, and back (N7): `{ kind = "player", userId }`, `{ kind = "world", id }`, `{ kind = "slot", userId, slot }`, `{ kind = "member", userId, world }`. A number stays a player and a plain string a world. |
| `serializers` | The combinators of the `serializer` of a slice: `record`, `array`, `map`, `bytes` for binary data, and the opt-in `compact` form with `plain` ([values](../values.md)). No serializer of a Roblox type: a game copies them from [Serializers for Roblox types](../guides/roblox-serializers.md). |
| `generateErasureTemplates(manifest, testers?)` | Every template to declare for Roblox's automatic erasure (N6): the key templates of `erasurePatterns`, and one data store template per store of players, `<game>.own.<env>.v<n>.u{UserId}` (and `.t<tester>` before the user id for each tester name), which names the store of every slot and member record of a player. Raises past the 100 templates an experience may declare. |
| `reconcileRecords(index, keys)` | The repair tool of N8: the keys a listing of a player's own store found (`readPages` over `ListKeysAsync`) against the index of the profile as stored. Answers `{ unlisted, missing }`: keys no entry names, and `ready` entries with no key. Writes nothing. |
| `createRobloxTextFilter(textService, contexts)` | The text filter of the engine, for the [player text](../modules/player-text.md) module of a game that builds its services itself. |
| `loadTesting()` | The entry `testing` below, loaded on demand: the main entry never loads it otherwise. |
| `plugin` | What a module builds on beyond the store and its `host` ([modules as plug-ins](../concepts/modules.md)): `readRecord`, `writeRecord`, `stampWritten`, `foldClock`, `carryKeyInfo` and `RECORD_FORMAT` for a module that writes the record of another server, `fillFromDefault` and `inferValidator`, `BUDGET_FLOOR`, and the generic helpers of the core. A game never needs it. |

`createRobloxServices(options?)` takes in `options`: `engine`, the engine to run over (`{ game, task, Instance, Enum?, warn? }`, for a spec with a fake one; the globals of the script when absent); `build`, what the game calls its build (the place version when absent); `count(name, amount)`, the counters of X3; and the game's own sinks, `fail(message)`, which receives every error the library catches (a listener, a collector or a resumed thread that raised, with its stack), and `log(event)`, which receives the structured events of the log (`setDebug`, [`debug`](options.md#debug)). A sink given replaces the output for what it receives; absent, errors go to `warn` prefixed `[kura] error: ` and events are printed one line each. With sinks:

```luau
local store = Kura.createStore({
    services = Kura.createRobloxServices({ log = sendToMyLogger }),
    storeName = "mygame",
})
```

Types are exported with it: `Store`, `Config`, `Slice<T>`, `Operation<A, R, T>`, `Result<R>`, `ApplyResult<R, T>`, `StepsResult`, `StepRefusal`, `StepCause`, `PlayerHandle`, `Reason`, `Pending<R>`, `SaveOutcome`, `Session`, `View`, `StorageState`, `StorageOption`, `LoadMode`, the definitions, the types of the entry `testing` (`MemoryWorld`, `PlayersStage`, `FailWhen`, `FailOp`, `SnapshotFiles`, `SnapshotJson`, `SnapshotOptions`, `CheckMigrationsOptions`) and what a module builds on (`Plugin`, `Host`, `SaveContext`, `Moved`, `StoredRecord`...). The ports of `Services` are exported too, so a game that writes its own stores or services for its specs never requires a file under `core/`: `DataStores`, `DataStore`, `Transform`, `KeyInfo`, `Tasks`, `Server`, `PlayersPort`, `TeleportResult`, `BudgetPort`, `RequestType`, `Json`, `LogEvent`, `LogLevel`, `LogStep`, `RobloxEngine` and `RobloxOptions`.


## The modules

Each module is a package of its own ([modules as plug-ins](../concepts/modules.md)), required by the alias the game gives it, `require(ServerStorage.Packages.Receipts)`. Its entry gives `create`, which turns it on for an instance, and exports the types of the module.

| Entry | What it is |
|---|---|
| `Receipts.create(store, config?)` | [Receipts](../modules/receipts.md): developer products, the purchase id and the grant in one write. |
| `GamePasses.create(store, config)` | [Game passes](../modules/game-passes.md): a permanent good granted once, only on a pass that was bought. |
| `Inbox.create(store, config?)`, `Inbox.sweepOutbox(...)` | [Transfers](../modules/transfers.md): gifts and every other move of value from one record to another; `sweepOutbox` for a tool. |
| `Gifts.create(store, receipts, inbox)` | [Gifts bought for another player](../modules/receipts.md#gifts-bought-for-another-player): the receiver saved before the prompt, the gift sent once through the inbox. |
| `Drops.create(store, inbox, config?)` | [Dropped items](../modules/transfers.md#dropped-items), built on the inbox. |
| `Orders.create(store, config?)` | [Orders](../modules/orders.md): what an admin, a tool or a system asks of a record held anywhere or by nobody, applied once by its owner. `apply(id, orderId, operation, args, from)` adds an order that runs an operation, `hold(id, orderId, from)` and `lift(id, orderId, from)` stop value moving out and end that, `refund(id, purchase, operation, args, from)` the order a refund ends as, `list(id)` what the key holds of them. Each yields and answers a `Result`. |
| `Shared.create(store, definition)` | [Shared data](../modules/shared.md): a value several servers write at once with no owner, a guild or a counter, in a key of its own. Its handle declares `operation({ name, run })`, `withPlayer(operation, { take, give, giveBack })` and `forget(fn)`; `applyFor(userId, sharedId, operation, args)` applies an operation exactly once through the player's record, `apply(sharedId, operation, args)` at most once from the server, both answering a `Pending` without yielding; `read(sharedId)` answers what this server last saw, `readAsync`, `forgetAsync` and `eraseAsync` yield. |
| `Transactions.create(store, config?)`, `Transactions.sweepTransactions(...)` | [Trades](../modules/trades.md) between records this server holds, all or nothing, decided in a store the library keeps; `sweepTransactions` for a tool. |
| `Switches.create(store, config?)` | [Switches](../modules/audit-and-switches.md#switches): features turned off live. |
| `Audit.create(store, sink, config?)`, `Audit.createAnalyticsSink(store, config?)`, `Audit.mapEconomyEvents(event, config)` | [Audit events](../modules/audit-and-switches.md#audit-events): one event per operation applied, handed to a sink in batches. |
| `PlayerText.create(store, config?)` | [Player text](../modules/player-text.md): stored raw, filtered at display. |
| `RateLimit.create(store, config)` | [Rate limit](../modules/rate-limit.md): a token bucket per player on the operations a game names. |

The types of a module are named through its entry: `Receipts.Receipts`, `Receipts.ReceiptInfo`, `Inbox.Inbox`, `Inbox.Transfer`, `Orders.Orders`, `Orders.Sender`, `Orders.SupportOrder`, `Orders.OrdersView`, `Shared.Shared<T>`, `Shared.Definition<T>`, `Shared.Operation<A, R, T>`, `Shared.OperationDefinition<T, A, R>`, `Transactions.Transactions`, `Switches.Switches`, `Drops.Drops`, `PlayerText.PlayerText`, `Audit.Audit`.

A second entry, `testing` (`Kura.loadTesting()`), is loaded only when a game's spec asks for it:

| Export | What it is |
|---|---|
| `createMemoryWorld()` | One simulated experience for the game's own specs: `server(jobId)` gives the services of one more server over shared stores and one clock; `advance`, `failNext(op, key, "before" | "after")`, `stop`, `freeze`, `thaw`, `setOutage`, `close`, `players(jobId)` (players that join and leave a server, for `bindPlayers`), and what the servers reported| "after")`, `stop`, `freeze`, `thaw`, `setOutage`, `close`, and what the servers reported (`warnings`, `failures`, `counts`, `logs`). |
| `checkDeclarations(declare)` | Runs the declarations of the game on a test instance and raises on a collision, naming both declarations. |
| `checkGameCode(declare, samples?)` | Calls each function of the game once through the yield check, then plays one visit on the memory world, and raises with every function that yields or raises where the library calls it (A12). |
| `snapshot(options)` | The snapshot test (S8, S9): keeps `<folder>/<slice>/serializer<n>.json` for each serializer entry and `v<m>.json` for each migration version, written when missing if `writeMissing`, never again; fails on an entry edited, removed or swapped, or a step removed. `options` is `{ declare, folder, files, json, samples?, writeMissing }`. |
| `checkMigrations(options)` | Loads every kept sample of every version through the current build, and a new player from the defaults and the studio values; fails on a refused load, a result that does not survive a save and a load, or a move added too late, naming the file and the sample. `options` is `{ declare, folder, files, json }`. |

The game hands in its files and its JSON (`Kura.SnapshotFiles`: `read(path)`, nil when missing, `write(path, contents)`, `list(folder)`; `Kura.SnapshotJson`: `encode`, `decode`), so the entry loads nothing of Lune. A buffer in a stored form is kept as `{ "$buffer": "<base64>" }`. [Studio and testing](../guides/studio-and-testing.md#snapshots-and-past-records) shows the spec of a game.

Tools that run in Lune over Open Cloud, outside any Roblox server, live in `tools/` of the repository and in neither entry:

| Function | What it is |
|---|---|
| `placeCloudOrder(call, request, orderId)`, `refundCloudOrder(call, refund)` (`tools/orders`) | [Placing an order from outside the game](../modules/orders.md#placing-an-order-from-outside-the-game): what `orders.place` and `orders.refund` do, through the data store entries of Open Cloud, with the same transform and the same answers. `call` is `{ transport, apiKey, target = { universeId, store, key }, written, limits? }`; `cloudStamp(os.time())` gives `written`. `lune run order` is their command line. |

## Configuration

`createStore` takes `storeName`, and optionally `testers`, `acknowledgedReset`, `kinds` and the options. Every option, with the scopes it can be set at, its default and what Studio does with it, is in [Options](options.md).

An unknown name, in the configuration or in a declaration, raises with the names that are known, so a typo never keeps a default silently.

## The instance

Five notions: **slice**, **read**, **update**, **operation**, **observe**. The calls that take a function of a slice's data are on [the slice handle](#the-slice-handle).

| Call | Yields | What it does |
|---|---|---|
| `slice(definition)` | no | Declares a slice and returns its typed handle. `key` and `default` are required; `kind`, `studio`, `validate`, `migrations`, `serializer`, and the options a slice may set, are optional. Totals and uniques are declared on the handle; left in the definition, they are refused. `migrations` is an append-only list of steps, each `{ label?, up, validate?, down? }` or a move `{ label?, reads, move, validate?, totals?, loses? }`: the position of a step is its version, the record keeps the version each slice is at (`meta.versions`), and a load runs, on a copy, the steps above it, all or none (`MigrationFailed`). `down` is the way back of `rollout = "twoStep"`: pure, given a copy, the value at this version to the value at the version before; a move cannot declare one, nor can the step after a label a move reads. `serializer` is one `Serializer<T>` (version 1) or an append-only list of them, each annotated `Kura.AnySerializer`: saves write with the last entry, a load decodes with the entry that wrote the stored form (`meta.serializers`). A version above a list answers `NewerData` before the lock ([design 30](../design.md#30-serializer-and-migration-lists)). A move takes data from other slices of the same kind of record: `reads = { inventory = "coinsRenamed" }` names a label of each source, and `move(old, sources)` gets this slice before the step and each source right after its labelled step; the source's next step drops what moved. `totals` measured before and after must match unless a lowered one is named in `loses`, and are required when the slice declares totals. Moves are checked once every slice is declared, at the first load (an error in Studio and tests, every load refused with `MigrationFailed` on a live server). |
| `retiredSlice(definition)` | no | Declares a slice that left the game, `{ key, serializer?, migrations? }`, which moves still read with the label `"retired"`. It has no handle. The save after the load removes its data and stores its migration version one above its list, so an older build refuses the record (`NewerData`). `kind` is the kind of record that held it, as the live slice had it. Before the first load. |
| `schema()` | no | The newest pair of versions of every live slice, `{ [key] = { serializer, version, switch } }`: the lengths of its serializer list and of its migration list, and the switch a tool turns on once every server runs the build, `schema.<slice>.serializer<c>.v<m>` ([Deploying a format change](../guides/deploying-a-format-change.md)) ([design 30.5](../design.md#305-saving-and-the-two-step-deployment)). |
| `read(id, slice)` | no | The value in memory, or `nil` when no session is held. |
| `apply(id, operation, args)` | no | Runs an operation. On success the result also carries `data`, the value the operation left in its slice, frozen, typed by the slice: the table `read` answers right after (A22). |
| `step(id, operation, args)`, `edit(id, slice, edit)` and `applyAll(steps)` | no | Several changes of one record, all or nothing (A19): `step` builds an operation step, `edit` an update step, a plain update of one slice with every rule of `update`. `Step` is a union tagged by `kind` (`"operation"` or `"update"`), which a game never writes. The results come in order: the result of each operation, the new value of each update; `data` holds, for each step, the value its slice was left with once every step was kept (A22). A refusal names the step that refused in `step`: `index`, `operation` (nil for an update), `slice`, and `cause`, by `kind`: `refused` (`result`, what `run` gave), `failed` (`failure`, with its stack), `invalid` (`message`) or `rule`; nil when the steps were refused as a whole. A transaction takes operation steps only. |
| `forPlayer(player)` | no | The calls of the instance bound to one player's profile (A24): `read(slice)`, `apply(operation, args)`, `step(operation, args)`, `edit(slice, edit)`, `applyAll(steps)`, `waitForLoad(maxSeconds?)`, and `userId`. `player` is a Player or a table with a numeric `UserId`, checked when called. `applyAll` refuses a step built for another id with `SeveralRecords`. |
| `canMoveValue(id)` | no | Whether value can move out of the record now: a state of this server's ownership (lease confirmed, last save `Saved`, not closing, no plug-in blocking), not a permission. Gameplay gains never need it. |
| `closing()` | no | True once the server began to shut down, for good (E4): loads, teleports and moves of value are refused with `Closing` from then. `signals.closing` tells the moment. |
| `saveAsync(id)` | yes | Saves now, and answers the outcome. |
| `loadAsync(id, cancelled?, mode?)` | yes | Loads a record and answers its session. `mode` is `"ask"` (the default: a holder is asked for the record) or `"quiet"`, the load of a tool: nothing is asked of a holder, the record is taken only when nobody holds it or its holder stayed still for a whole lease, and a holder that lives answers `Held`. |
| `waitForLoad(id, maxSeconds?)` | yes, unless the record is held | Yields until this server holds the record and answers its session, or why not (A23): the reason its load was refused with, `Left` (its loader gave it up because the player left, as `bindPlayers` does), `Timeout` once `maxSeconds` passed, `Closing`. Woken by the load or its limit, never by a poll. It starts no load. |
| `teleportAsync(id, send, cancelled?)` | yes | Saves and releases the record in one write, then calls `send`, the game's call to `TeleportService`, only when that write is `Saved`. When the teleport does not happen the reason says why (`Releasing`, `Busy`, `SaveFailed`, `SaveUnknown`, `NotOwned`, `SendFailed`, `ReloadFailed`) and the player keeps a session here, the same one or the record loaded again. |
| `viewAsync(id)` | yes, unless the record is held here or the view is kept | Reads a record without taking it (A17): one read of the key, never a write, so a profile card, a public inventory or the visit of an absent player costs no session. Answers a `View`: `exists` (false when the key holds nothing: `read` then answers `nil`, never the defaults), `held` (another server holds the record, and this is what it last saved, at most a renewal period behind its memory), and `read(slice)`, the value decoded and migrated as a load would, frozen, typed by the slice. `info` (A31) is what the key says of the record, as `info(id)` below gives it: the numbers of each slice as stored, the count of sessions, the times of the key info, and for a record another server holds its `holder`: `server` (its job id), `place` and `since` (when it took the record, on that server's own clock), read only; `nil` when the key holds nothing. A view has no time away: `loaded`, `lastOwnerWrite` and `awaySeconds` are `nil` there. A record held here is answered from memory. Kept `viewSeconds` for every caller of the server; calls in flight for one record share one read. Refused with `Limited` before anything is sent when the server's read budget is down to what its loads need, or past `viewReadsPerMinute`, so a view never delays a load; with a load's reasons (`NewerData`, `Corrupt`, `Erased`, `MigrationFailed`, `OtherMode`), and `ReadFailed` when the read failed. Nothing that moves value may rest on a view: it may be stale, and it grants nothing. |
| `sessionOf(id)` | no | The session this server holds for an id, or `nil`. |
| `state(id)` | no | Where the record of an id stands on this server (A29): `"None"`, `"Loading"`, `"Held"`, `"Teleporting"` or `"Releasing"` (`RecordState`), and while it is loading what the load waits for: `"Reading"` the key, `"Waiting"` for another server that holds it, `"Resolving"` while the plug-ins resolve it before `loaded` (`LoadPhase`). `"None"` covers a record never loaded here and a released one: `released` says how a session ended. Annotate the local under the old solver: `local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(id)`. |
| `releaseAsync(session, reason?)` | yes | Saves and releases a session. `reason` is why, for `released` and the `beforeSave` hooks (A30): `"Released"` when omitted, `"Left"` for a player who left, as `bindPlayers` gives; any other raises. |
| `info(id)` | no | What this server knows of the record it holds for an id (A31), frozen, or `nil` when it holds none: `isNew` (this session is the record's first player session), `sessions` (the player sessions it had, this one included; a tool's quiet load does not count, and a record from before the count starts from its acquisitions), `created` and `updated` (seconds on the clock of the data store service, from its key info: the creation of the key and the last write of this session that landed): dates to show, never a duration to compute against `os.time`. The time away (A20): `loaded`, the service's stamp of the write that took the record for this session, `lastOwnerWrite`, the stamp of the last save of the session before, and `awaySeconds`, their difference, never below 0, over the true time away by one renewal period at most and never under; each `nil` when the record cannot say (a first session, a quiet load, the `unlocked` mode), never guessed. `format`, and `versions` and `serializers`, the migration version and the serializer version of each slice this build declares, as the data in memory is at and every save writes them (S2, S4); `userIds` and `metadata`, what the key info carries. `holder` is `nil` here: this server holds the record. Read only. |
| `observe(bind)` | no | Calls `bind` for every held session, now and later; what it returns runs when the session ends. |
| `nameOf(id)` | no | The store and key of a record. |
| `allow(hook)` | no | Asks `hook` before every operation and plain update of the game, and before the debits and restores of the modules (`request.origin`); a reason it returns refuses the call. Never asked about a credit or a purchase grant, which the core applies whatever the hooks say. Returns the function that removes it ([Writing a small module](../concepts/writing-a-module.md)). |
| `beforeSave(hook)` | no | Calls `hook(id, last, reason)` before each save of a record this server holds, while it is held (A27): what the hook changes goes through `apply`, `update` or `applyAll`, fires `changed`, and is in that save. `last` is true for the save that ends the session here (a release, a teleport, the shutdown), run once when it is asked for, and `reason` then says why, as `released` will (A30). Never yields; what it returns removes the hook. |
| `setDebug(on)` | no | Switches the `debug` events of the protocol on or off, live, on this server. |
| `storage()` | no | Where the records of this instance live (A18): `"roblox"`, Roblox's data stores, or `"memory"`, memory stores chosen at its start in Studio when Studio has no access to the data stores ([`storage`](options.md#storage)); `"probing"` in the instants its one probing read takes. Never `"memory"` on a live server. |
| `createRecordAsync(id)`, `deleteRecordAsync(id)`, `listRecords(userId)`, `listMembers(worldId)`, `idOf`, `subjectOf` | | The records of a player beyond the profile: [Several records per player](#several-records-per-player). |
| `health()` | no | The health of the data stores as this instance sees them (A32): `"Healthy"`, `"Degraded"` (two failed, throttled or unanswered data store calls in the last two minutes, or saves held back by the request budget) or `"Outage"` (five, and at least half the calls). Goes back on its own once the incidents are two minutes old. `signals.healthChanged` tells each change. |
| `saveInfo(id)` | no | What this server knows of the saves of a record it holds (A32), frozen and with no request: `savedAt`, the time (`os.time` of this server) its last save landed; `outcome`, what its last save answered; `dirty`, whether a change waits for a save; `bytes`, the size of the record its last confirmed save measured. `nil` when no session is held; `savedAt`, `outcome` and `bytes` are `nil` before the first save of the session. |
| `resetAsync(id)` | yes | Sets every slice of one record back to what a new record starts with (A28): through its session when this server holds it, then saved; else by a quiet load, the reset and a release. Answers the outcome of the save. Refused with `Held` while another server holds it, and with a plug-in's reason while a slice is reserved. The zones stay: purchase ids, markers, transfers on their way. Each slice fires `changed`, with no operation. |
| `eraseAsync(id)` | yes | Erases one record for good (X5): released here if held here, fenced with the erasure mark, its key removed. `Held` while another server holds it, `Busy` while value is on its way. A player's slots and member records are erased before the profile, which lists them ([recipe](../guides/recipes.md#reset-or-erase-a-player)). |
| `readQuarantineAsync(id)` | yes | The quarantine copy of a record a load refused as `Corrupt` (I4): `{ store, key, raw, detail, version, updatedTime, at, server }`, `raw` being the stored value as the data store gave it. Nil when there is none; `ReadFailed` when the read failed. `eraseAsync` also removes the copy ([recipe](../guides/recipes.md#repair-a-corrupt-record)). |
| `repairCorruptAsync(id, record)` | yes | Puts a fixed record in place of a corrupt one (I4), in one conditional write, then removes the copy. `Invalid` when `record` would not load, or when the key no longer holds a value refused as `Corrupt` (nothing is written over a record that loads); `SaveFailed` when the write gave no answer. The owner is cleared, so the next load takes the record at once. |
| `exportAsync(userId)` | yes, unless every record is held here | Every record of a player, read only, for a data-access request (X5): a `PlayerExport`, `{ userId, records }`, the profile first, then the slots and member records its index lists in the order they were created. Each `ExportedRecord` is `{ id, kind, status, data, reason?, detail? }`: `status` is `"found"`, `"absent"` (the key holds nothing) or `"refused"` with a load's reason, `ReadFailed`, or `Limited` when the read budget is down to what the loads need. `data` holds each slice in its stored form, the plain tables a data store keeps (what `HttpService:JSONEncode` takes), migrated to this build. A record held here comes from memory; any other from one fresh read of its key, so a record held elsewhere gives what its server last saved. Takes nothing and writes nothing ([recipe](../guides/recipes.md#export-a-players-data)). |
| `listVersionsAsync(id, fromMs?, toMs?)` | yes | The versions a record's key keeps (X2), oldest first, optionally between two times in milliseconds since the Unix epoch: a list of `RecordVersion`, `{ version, createdMs, deleted }`. Roblox keeps one version per UTC hour, dated by the first write of the hour, and one for a removal (`deleted`). Read only. `ReadFailed` when a page could not be read, or the storage keeps no versions (the memory stores of Studio). |
| `restoreAsync(id, atMs, options?)` | yes | Restores one record to the version its key held at `atMs` (X2): that version decoded through the serializers and migrations of a load, put in every slice by a quiet load, then released; answers the outcome of the save. The zones of now stay (purchase ids, markers, the index), and each slice fires `changed` with no operation. Refused with `Held` while any server holds the record, this one included (release it first), `Busy` while value is on its way, `Erased` for a version that holds the erasure mark or a key that holds nothing now, unless `options.notErased` states the player was not erased, `Invalid` for a time when the key held nothing, a load's reasons, and `ReadFailed` ([recipe](../guides/recipes.md#restore-a-player)). |

## The slice handle

What `slice` returns carries every call that takes a function of the slice's data. There the type of the data is known, so that function needs no annotation under either type solver ([design 9.4](../design.md#94-completion-and-type-errors-under-both-solvers)).

| Call | Yields | What it does |
|---|---|---|
| `total(name, measure)` | no | Declares a quantity that is value: lowering it is a move of value. Before the first load. A total summed over a list of items is measured with `perItem(items, count)`. |
| `uniques(list)` | no | Declares how the unique items held are listed: dropping one is a move of value. Once, before the first load. |
| `operation(definition)` | no | Declares a named operation: `name`, `run`, and optionally `category`, `once`, `marker` and `writes`. `marker(args)` names a marker the record keeps for good once the operation applied: an application whose marker the record holds is refused with `Duplicate`, across servers and visits (A26). Any other field is refused. |
| `action(definition)` | no | Declares an operation with no arguments (A25): the same fields, with `run(data)`. Its handle is an `Operation<nil, R, T>`, applied as `apply(id, action)` and `step(id, action)`. |
| `update(id, edit)` | no | Replaces the value with what `edit` returns. An edit that returns `nil`, or the value it was given, changes nothing and fires nothing. |
| `changed(listener)` | no | Every change of the slice, `(id, new, old, operation, args)`: the new and old value, and the name and the arguments of the operation, both nil for a plain update. |
| `observe(watch)` | no | Calls `watch(id, value)` with the value of the slice in every record held, then with each new value, and with its value in each record loaded later (A22). Returns the function that stops it. |
| `allow(hook)` | no | `store.allow` for this slice alone: the same `request` and answers, asked only about operations and updates of the slice, among the instance's hooks in the order they were all added. Returns the function that removes it; a slice may have several. |
| `beforeSave(collect)` | no | Lets a feature hand over a value when a save takes its snapshot. What it returns replaces the slice and fires `changed`, with no operation (A27). |
| `key`, `default` | | The slice's key and default. |

## Several records per player

A game that sells save slots, or whose worlds keep something per player, declares the kinds it uses in `kinds` and the slices each kind holds (`slice({ key, default, kind = "slot" })`; a slice with no `kind` is held by profiles and world records, as before). A slot and a member record are records of their own, with their own session, lock and saves, stored in the player's own store `<game>.own.<env>.v<n>.u<userId>` under the key `s<slot>` or `w<world>`, which one data store template erases (`generateErasureTemplates`).

| Call | Yields | What it does |
|---|---|---|
| `listMembers(worldId)` | no | Every player with a record in a world held here, from its members: `{ userId, state }`, sorted by user id. A member is written before the record exists, so a player with a record is never missing; a `creating` member whose record never came leaves at a later load of the world. |
| `idOf(subject)`, `subjectOf(id)` | no | Between a subject and its id (see [the package](#the-package)). |

A crash at any step leaves an entry that says what was under way: the next load of the profile finishes it (a `creating` entry whose key exists becomes `ready`, one whose key does not leaves; a `deleting` entry is deleted again), and the next load of the world does the same for its members. Each record held renews at the period of the profile, 10 seconds: the lease is not written in the record, so a longer period for one kind would need every server to agree on it. With a profile and a slot per player, the renewals of a full server take 36.6 % of the write budget of the experience instead of 26 %, and the budget port lengthens each period to about 12.6 seconds to keep within it (scenario `fullServerSlotRenewals`).

## Results

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`, in the core and in every module. `Reason` is one closed union of all of them (`Kura.Reason`): when each one happens, and what a game does about it, is in [Reasons](reasons.md).

A match on `result.reason` ends with a helper of the game's own, `exhaustiveMatch(value: never): never` ([Reasons](reasons.md#handling-a-reason) shows its three lines), so a reason added to the library is an error of the game's analysis, not a blank message in production. Match on `result.reason`, never on the table: the old solver narrows a tag only.

## Save outcomes

`Saved`, `NotOwned`, `Failed`, `Unknown`. See [Sessions and the lease](../concepts/sessions.md#saves-and-renewals-are-one-write).

## Signals

On `store.signals`, each with `connect(listener)` returning a cleanup:

| Signal | Fires when |
|---|---|
| `loaded` | A session is held, after every plug-in finished its load work. With `isNew`, true for the first player session of the record only, and its count of sessions, this one included (A31). |
| `saved` | A save ended, with its outcome and revision. |
| `saveResolved` | An `Unknown` save was settled by a later write. |
| `canMoveValueChanged` | The answer of `canMoveValue` changed. |
| `sessionLost` | Another server holds the record; this session ended. |
| `released` | The session was released, with how: `Saved`, `Requested`, `NotOwned` or `Unknown`, then why it ended (`EndReason`, A30): `Left`, `Released`, `Shutdown`, `Teleported`, `Requested` (another server asked for it), `Replaced` (a newer load here), `Erased` or `LoadStopped`. |
| `closing` | The server began to shut down (E4): once, before any plug-in is told and any record released. A listener stops new work (a shop, a trade); it must not yield. |
| `applied` | An operation was applied, with its measured deltas, its arguments (`args`), the value it left (`data`) and where it came from (`origin`: `game`, `debit`, `credit`, `receipt`, `restore`, or `order` for a support order its owner applied). |
| `healthChanged` | The answer of `health()` changed, with the new one (A32). |
| `corrupt` | A load was refused as `Corrupt`, with the id and what is wrong, once per refused load, after the raw value went to quarantine (I4). For monitoring. |

## Testing in Lune

The library ships its simulated services to games, so a game tests its own operations under failures: the entry `testing` above, shown in [Studio and testing](../guides/studio-and-testing.md#test-your-game-in-lune).
