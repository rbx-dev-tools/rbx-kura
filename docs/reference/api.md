# API reference

The public API of version 0.1.0, as a game uses it from the one entry `require(ServerStorage.PlayerData)`. The types in `src/PlayerDataTypes.luau` and `src/ResultTypes.luau` are the authority; [Getting started](../getting-started.md) shows every call in one game file that the specs run.

## The package

| Export | What it is |
|---|---|
| `createPlayerData(services, config)` | Builds an instance: the registry of slices and operations, the sessions of this server, the plug-ins. A game makes one. |
| `createRobloxServices(engine, options?)` | The services over the real engine. The game passes `{ game, task, Instance, warn }`; the library names no Roblox global, so the same code runs in Lune. |
| `bindPlayers(playerData, services, messages)` | The default link between players and sessions: load on arrival, release on departure, send away on a failed load or a lost session. |
| `buildName`, `parseName` | The one place an id becomes a store name and a key, and its inverse. |
| `perItem(items, count)` | The measure of a total summed over the items of a list, for `slice.total`: each frozen item keeps what it adds, so an operation counts only the items it made. |
| `exhaustiveMatch(reason)` | Ends a match on `result.reason`: a reason the match does not handle is an error of the analysis, under both solvers. |
| `createReceipts(playerData, config?)` | [Receipts](../modules/receipts.md): developer products, the purchase id and the grant in one write. |
| `createInbox(playerData, config?)` | [Transfers](../modules/transfers.md): gifts and every other move of value from one record to another. |
| `createDrops(playerData, inbox, config?)` | [Dropped items](../modules/transfers.md#dropped-items), built on the inbox. |
| `createTransactions(playerData.host, config)` | [Trades](../modules/trades.md) between records this server holds, all or nothing. |
| `createSwitches(playerData, ports, config?)` | [Switches](../modules/audit-and-switches.md#switches): features turned off live. |
| `createAudit(playerData, ports, sink, config?)`, `createAnalyticsSink(analytics, config?)` | [Audit events](../modules/audit-and-switches.md#audit-events): one event per operation applied, handed to a sink in batches. |
| `createPlayerText(playerData, config)`, `createRobloxTextFilter(textService, contexts)` | [Player text](../modules/player-text.md): stored raw, filtered at display. |
| `codecs` | Codecs of Roblox datatypes and their combinators (`record`, `array`, `map`, `compact`), for the `codec` of a slice ([values](../values.md)). |

Types are exported with it: `PlayerData`, `Config`, `Slice<T>`, `Operation<A, R>`, `Result<R>`, `Reason`, `Pending<R>`, `SaveOutcome`, `Session`, the definitions, and what each module returns (`Receipts`, `ReceiptInfo`, `Inbox`, `Transfer`, `Transactions`, `Switches`, `Drops`, `PlayerText`, `Audit`).

A second entry, `testing` (`require(PlayerData.testing)` in a game, `src/testing` in Lune), is never loaded by the main one:

| Export | What it is |
|---|---|
| `createMemoryWorld()` | One simulated experience for the game's own specs: `server(jobId)` gives the services of one more server over shared stores and one clock; `advance`, `failNext(op, key, "before" \| "after")`, `stop`, `freeze`, `thaw`, `setOutage`, `close`, and what the servers reported (`warnings`, `failures`, `counts`, `logs`). |
| `checkDeclarations(declare)` | Runs the declarations of the game on a test instance and raises on a collision, naming both declarations. |

## Configuration

`createPlayerData` takes `game` and `dataVersion`, and optionally `environment`, `place`, `testRun` and the options. Every option, with the scopes it can be set at, its default and what Studio does with it, is in [Options](options.md).

An unknown name, in the configuration or in a declaration, raises with the names that are known, so a typo never keeps a default silently.

## The instance

Five notions: **slice**, **read**, **update**, **operation**, **observe**. The calls that take a function of a slice's data are on [the slice handle](#the-slice-handle).

| Call | Yields | What it does |
|---|---|---|
| `slice(definition)` | no | Declares a slice and returns its typed handle. `key` and `default` are required; `studio`, `validate`, `migrations`, `codec`, and the options a slice may set, are optional. Totals and uniques are declared on the handle; left in the definition, they are refused. `migrations` is an append-only list of steps, each `{ label?, up, validate?, down? }` or a move `{ label?, reads, move, validate?, totals?, loses? }`: the position of a step is its version, the record keeps the version each slice is at (`meta.versions`), and a load runs, on a copy, the steps above it, all or none (`MigrationFailed`). `codec` is one `Codec<T>` (version 1) or an append-only list of them, each annotated `PlayerData.AnyCodec`: saves write with the last entry, a load decodes with the entry that wrote the stored form (`meta.codecs`). A version above a list answers `NewerData` before the lock ([design 30](../design.md#30-codec-and-migration-lists)). A move takes data from other slices: `reads = { inventory = "coinsRenamed" }` names a label of each source, and `move(old, sources)` gets this slice before the step and each source right after its labelled step; the source's next step drops what moved. `totals` measured before and after must match unless a lowered one is named in `loses`, and are required when the slice declares totals. Moves are checked once every slice is declared, at the first load (an error in Studio and tests, every load refused with `MigrationFailed` on a live server). |
| `retiredSlice(definition)` | no | Declares a slice that left the game, `{ key, codec?, migrations? }`, which moves still read with the label `"retired"`. It has no handle. The save after the load removes its data and stores its migration version one above its list, so an older build refuses the record (`NewerData`). Before the first load. |
| `schema()` | no | The newest pair of versions of every live slice, `{ [key] = { codec, version } }`: the lengths of its codec list and of its migration list ([design 30.5](../design.md#305-saving-and-the-two-step-deployment)). |
| `read(id, slice)` | no | The value in memory, or `nil` when no session is held. |
| `apply(id, operation, args)` | no | Runs an operation. |
| `step(id, operation, args)` and `applyAll(steps)` | no | Several operations on one record, all or nothing. |
| `canMoveValue(id)` | no | Whether value can move out of the record now: a state of this server's ownership (lease confirmed, last save `Saved`, not closing, no plug-in blocking), not a permission. Gameplay gains never need it. |
| `saveAsync(id)` | yes | Saves now, and answers the outcome. |
| `loadAsync(id, cancelled?, mode?)` | yes | Loads a record and answers its session. `mode` is `"ask"` (the default: a holder is asked for the record) or `"quiet"`, the load of a tool: nothing is asked of a holder, the record is taken only when nobody holds it or its holder stayed still for a whole lease, and a holder that lives answers `Held`. |
| `teleportAsync(id, send, cancelled?)` | yes | Saves and releases the record in one write, then calls `send`, the game's call to `TeleportService`, only when that write is `Saved`. When the teleport does not happen the reason says why (`SaveFailed`, `SaveUnknown`, `NotOwned`, `SendFailed`, `ReloadFailed`) and the player keeps a session here, the same one or the record loaded again. |
| `sessionOf(id)` | no | The session this server holds for an id, or `nil`. |
| `releaseAsync(session)` | yes | Saves and releases a session. |
| `observe(bind)` | no | Calls `bind` for every held session, now and later; what it returns runs when the session ends. |
| `nameOf(id)` | no | The store and key of a record. |
| `allow(hook)` | no | Asks `hook` before every operation and plain update of the game, and before the debits and restores of the modules (`request.origin`); a reason it returns refuses the call. Never asked about a credit or a purchase grant, which the core applies whatever the hooks say. Returns the function that removes it ([Writing a small module](../concepts/writing-a-module.md)). |
| `setDebug(on)` | no | Switches the `debug` events of the protocol on or off, live, on this server. |

## The slice handle

What `slice` returns carries every call that takes a function of the slice's data. There the type of the data is known, so that function needs no annotation under either type solver ([design 9.4](../design.md#94-completion-and-type-errors-under-both-solvers)).

| Call | Yields | What it does |
|---|---|---|
| `total(name, measure)` | no | Declares a quantity that is value: lowering it is a move of value. Before the first load. A total summed over a list of items is measured with `perItem(items, count)`. |
| `uniques(list)` | no | Declares how the unique items held are listed: dropping one is a move of value. Once, before the first load. |
| `operation(definition)` | no | Declares a named operation: `name`, `run`, and optionally `category`, `once` and `writes`. Any other field is refused. |
| `update(id, edit)` | no | Replaces the value with what `edit` returns. An edit that returns `nil`, or the value it was given, changes nothing and fires nothing. |
| `changed(listener)` | no | Every change of the slice, with the new and old value and the operation's name. |
| `allow(hook)` | no | `playerData.allow` for this slice alone: the same `request` and answers, asked only about operations and updates of the slice, among the instance's hooks in the order they were all added. Returns the function that removes it; a slice may have several. |
| `beforeSave(collect)` | no | Lets a feature hand over a value when a save takes its snapshot. |
| `key`, `default` | | The slice's key and default. |

## Results

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`, in the core and in every module. `Reason` is one closed union of all of them (`PlayerData.Reason`): when each one happens, and what a game does about it, is in [Reasons](reasons.md).

A match on `result.reason` ends with `exhaustiveMatch`, so a reason added to the library is an error of the game's analysis, not a blank message in production. Match on `result.reason`, never on the table: the old solver narrows a tag only.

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

## Testing in Lune

The library ships its simulated services to games, so a game tests its own operations under failures: the entry `testing` above, shown in [Studio and testing](../guides/studio-and-testing.md#test-your-game-in-lune).
