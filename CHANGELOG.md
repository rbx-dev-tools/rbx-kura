# Changelog

What changes for a game that uses the library. The requirements have their own changelog in
[`docs/requirements.md`](docs/requirements.md#changelog).

## 2.0.x (unreleased)

## 2.0.1 (2026-12-11)

### Changed

- **`TooManyRequests` is waited on as a throttle.** A data store error whose text holds
  `TooManyRequests`, as a production game logged at busy times, now holds back the writes that
  can wait for the longer pause of an experience-level throttle (20 s and up to half as much
  again), and counts as `throttled` in the health of the calls. A dropped request is also known by
  the words `request dropped` or `queue was full` wherever they stand in the message. Whether such
  a write landed is still unknown, as before.

### Fixed

- **A release whose tries keep failing makes a last one before it gives up.** The back-off
  between the tries of a release (1, 2, 4, 8 s, then a renewal period) could carry the next try
  past the 25 s a release has, and the release then gave up with up to a period left unused: a
  throttle that ended in that time cost the player what the release carried, up to the last
  moments of play (the bench's `matchEnd`, seed 27). The last pause is now cut so one more try
  goes 3 s before the end.
- **A late copy of a load's first write no longer locks a record nobody serves.** A call to the
  data store that raised or timed out can still land later. When the first write of a load did,
  after the load had retried, played and released the record, it found the record free and took
  it for the session that had ended: the player's next join waited out that lease (about 30 s),
  and after an erasure the late write could create the record again. The first write now carries
  the epoch of the read it was decided on and takes the record only in that epoch; nothing new is
  stored (the bench's `soupSwarm` seed 6 and story `lateAcquire`).

## 2.0.0 (2026-12-09)

### Changed

- **Breaking, stored format: the zone `meta.tx` of the transactions module is smaller.** An
  outcome is stored as a whole number, `n` for an applied trade and `-n` for an aborted one,
  instead of `{ n, outcome }`; the count of trades and the server that started a pending trade
  are no longer stored, since they are read back from the outcomes and from the trade's id. About
  45 bytes an outcome instead of 71, so about 0.9 KB instead of 1.4 KB for 20 outcomes. The API
  is unchanged: `listAsync` answers the same `TradesView`
  ([A record's trades](docs/modules/trades.md#a-records-trades)).
- This build reads only the new form. A record that traded under 1.x still loads, but forgets the
  outcomes it remembered, so a late copy of one of those trades is no longer refused, and its
  trades are numbered from 1 again; its next write stores the new form. **Wipe a test store that
  may hold a trade in flight** before moving it to this version. Until that write, `eraseAsync`
  and `restoreAsync` answer `Busy` for such a record, whose stored count is now an unknown field
  of the zone. A build of 1.2 or older that reads a record written by this one (a rollback) skips
  its outcomes too.
- The golden records cover the zones of the modules: a case `modules` plays two records that
  traded, bought a product, sent and received a transfer and were given an order.

## 1.2.0 (2026-12-07)

### Added

- [Never write a held record by hand](docs/guides/support-tools.md#never-write-a-held-record-by-hand):
  why a plain write from outside skips the session check, what is safe (reading), and the calls
  that change a record safely.
- The recipe [Reward another player, online or not](docs/guides/recipes.md#reward-another-player-online-or-not):
  a referral credit placed as an order, once, wherever the referrer is.
- The recipe [Watch the flow of value](docs/guides/recipes.md#watch-the-flow-of-value): each change
  of a valuable sent to the economy events of `AnalyticsService` (sources and sinks per currency),
  an alarm on what one player gains in an hour, and the look at a suspect, with no scan of the
  records.
- **`transactions.listAsync(id)`**: what the key of a record holds of its trades, read fresh,
  never the cache: the outcomes it remembers (`outcomesKept`), the oldest first, and the trade in
  the middle with its steps. Nothing new is stored. New types `Transactions.TradesView`,
  `Transactions.PastTrade` and `Transactions.Prepared`
  ([A record's trades](docs/modules/trades.md#a-records-trades)). The recipe
  [Watch the flow of value](docs/guides/recipes.md#watch-the-flow-of-value) lists the suspect's
  last trades with it.
- A server that holds more records than its writes can renew now says so once, in the console,
  and counts it (`records.overCapacity`): more than (60 + 40 x players) x `renewSeconds` / 60
  records, counted across every store of the server (players and worlds together), checked when a
  record is loaded and again when a periodic save waits for the budget. Nothing is refused and the
  API is unchanged ([How many records a server can hold](docs/guides/recipes.md#how-many-records-a-server-can-hold)).

## 1.1.0 (2026-12-04)

### Added

- **`store.signals.problem`**: one event for each save or trade problem a game must notice, with
  a closed `kind` (`SaveFailed`, `SaveUnknown`, `Throttled`, `LoadFailed`, `Corrupt`,
  `SessionLost`, `ReleaseFailed`, `CollectRefused`, `Unhealthy`, `TradeStuck`, `TradeUnresolved`,
  `TradeUnreadable`), the record's `id`, `store` and `key`, a `detail` sentence, the trade's id,
  the server and the time. Each problem is also printed as one `[kura]` line, with or without a
  listener; a trade problem comes once per record. New types `Kura.Problem` and
  `Kura.ProblemKind`. A recipe forwards them to a webhook with a rate limit
  ([See problems during a playtest](docs/guides/recipes.md#see-problems-during-a-playtest)).
- **`store.setDebug(on, ids?)`**: with a list of ids, the debug log covers only those records.
  `setDebug(on)` works as before.
- **`host.problem`**, for a module: reports a problem through the same signal. The transactions
  module reports `TradeStuck`, `TradeUnresolved` and `TradeUnreadable` through it.

### Changed

- The warnings of a failed save, a refused load, a corrupt record, a lost session, a refused
  `beforeSave` value and a stuck or unreadable trade are now the line of their problem,
  `<kind> <store>/<key>: <detail>`. A save that failed or got no answer, a load that timed out,
  a release that did not land and data stores turning `Degraded` or `Outage`, which printed
  nothing before, now print their line. A streak of failed saves of one record prints once: the
  next line comes after a save of that record lands.

## 1.0.1 (2026-12-04)

### Fixed

- **A committed trade always applies.** Its steps no longer meet the size limits of the library
  (a slice's `maxBytes`, the record's 3 MiB): a slice the trade does not reserve may grow between
  the prepare and the resolve, and the trade then stayed stuck with a record that no longer
  loaded. The save still measures the 4 MiB limit of the service.
- **A decision key this build cannot read is never written over**, and a stored decision is
  adopted only when it names the same participants: either case leaves the trade unresolved,
  counted and warned, instead of applying it by another outcome.

### Changed

- **The limits of the transactions module are checked at `create`**: `abortSeconds` 1 to 300,
  `outcomesKept` 1 to 100, `maxParticipants` 1 to 32. A value out of range raises; before,
  `outcomesKept = 0` left a record `Busy` for the rest of its session.

## 1.0.0 (2026-12-04)

### Fixed

- **A step may carry bytes that are not UTF-8** (the file of a terrain region): such a string is
  stored as a buffer and the operation receives the same string. Before, every prepare of such a
  trade failed with `PrepareFailed`. A quarantine copy keeps such strings as buffers too.
- **The memory world of `Kura.Testing`** refuses a value the service cannot store
  (`104: Cannot store this value in a data store`), so a game test meets that refusal; `put`
  still plants anything.

### Removed

- The compact serializer, `Kura.serializers.compact` and `Kura.serializers.plain`: an encoding,
  not a safeguard of value. A slice that must be smaller takes a serializer of the game's own.
- The option `returnSeconds` of the drops module: an item nobody picks up goes back to its owner
  after a fixed library constant (300 seconds), so no setting can keep it away. `maxItems` stays.
- `shared.apply`, the shared mode with no player side (a global counter written by a server,
  at most once): a shared value is written through a player's record with `applyFor`, exactly
  once. `maxPending` now bounds only the erasures `forgetAsync` queues.
- Several records per player (save slots and member records): the option `kinds`, the slice and
  retired slice field `kind`, `Store.createRecordAsync`, `Store.deleteRecordAsync`,
  `Store.listRecords`, `Store.listMembers`, `Store.idOf`, `Store.subjectOf`, `Kura.idOf`,
  `Kura.subjectOf`, `Kura.generateErasureTemplates`, the types `Kura.ErasureTemplates`,
  `Kura.ListedRecord`, `Kura.Member`, `Kura.Subject`, `Kura.CreateRecordReason`,
  `Kura.DeleteRecordReason`, the entry `own` of `storeNames`, the reasons `WrongKind` and
  `NotListed`, and the log step `repair`. A player has one record, the profile; a world keeps
  what it needs per player in its world record. `erasurePatterns` gives the templates to declare.
  The orders module answers `Invalid` where it answered `WrongKind`.
- The game passes module (`kura/game_passes`) and its record zone `meta.passes`.
- The modules `kura/rate_limit`, `kura/player_text`, `kura/audit` and `kura/switches`, the
  `channel` of transfers and transactions, and `Kura.internal.findRobloxEngine`: close a feature
  with `store.allow`; `rollout = "twoStep"` now takes the option `rolloutSwitch`.
- `store.host` leaves `Store`, and `Kura.plugin` is renamed `Kura.internal`, whose `hostOf(store)`
  gives the modules of this repository the host. Both stay outside the 1.0 promise.
- The module types a game never names leave the entries of the modules, so they stay outside the
  1.0 promise: `Drops.Grounded`, `Drops.Dropped`, `Drops.State`; `Gifts.Intent`,
  `Gifts.Context`; `Inbox.Limits`, `Inbox.DepositOutcome`, `Inbox.DeliveryAnswer`,
  `Inbox.DepositDecision`, `Inbox.CreditOutcome`, `Inbox.DepositSeen`, `Inbox.Source`,
  `Inbox.State`; `Orders.OrderRequest`, `Orders.Refund`, `Orders.Limits`, `Orders.PlaceDecision`,
  `Orders.PlaceSeen`, `Orders.ApplyOutcome`, `Orders.State`; `Receipts.Id` (use `Kura.Id`),
  `Receipts.SessionState`, `Receipts.Context`; `Shared.WriterLog`, `Shared.Refusal`,
  `Shared.Stored`, `Shared.Sent`, `Shared.Answer`, `Shared.Rules`, `Shared.Declared`,
  `Shared.Intent`, `Shared.Zone`, `Shared.Waiting`, `Shared.Queue`, `Shared.Seen`,
  `Shared.State`; `Transactions.OperationRef`, `Transactions.Grouped`,
  `Transactions.DecisionState`, `Transactions.Decision`, `Transactions.Prepared`,
  `Transactions.Recorded`, `Transactions.Zone`, `Transactions.Memory`, `Transactions.Phase`,
  `Transactions.Hold`, `Transactions.Run`, `Transactions.Limits`, `Transactions.State`,
  `Transactions.SweepPorts`.
- `Kura.callGame`, `Kura.readPagesAsync`, `Kura.buildName` and `Kura.parseName` move to
  `Kura.internal`, outside the 1.0 promise: a game names the store and key of a record with
  `store.nameOf(id)` and checks that its code does not yield with `Testing.checkGameCode`.
- `store.exportAsync` answers `{ userId, record }` instead of `{ userId, records }`: a player has
  one record. `ExportedRecord` loses `id` (the `userId` beside it) and `kind` (always
  `"player"`), and the type `Kura.RecordKind`, which nothing public used any more, leaves the
  entry.
- The reserved field `Services.messaging`: the library sends and receives no message (P5).
- The `unlocked` mode: the option `mode` itself goes, since `"session"` would be its only value,
  with the reason `OtherMode`, which nothing else answered. Every instance keeps one owner per
  record and a lease. Data with no value (settings) is a slice of the profile like any other.
  For modules: the `Plugin` field `movesValue`, which only served that mode, is gone too.
- `freshOnJoin`, the fresh start of a player who joins a test place: the option, the mark
  `handoff` a teleport left in the stored owner, the zone `meta.fresh`, `RecordInfo.cleared`
  (`info(id).cleared`), the counter `load.cleared` and the log step `fresh`. A test place that
  must start from the defaults gives itself its own `storeName`
  ([Studio and testing](docs/guides/studio-and-testing.md)). A stored record that still holds a
  `handoff` field or a `fresh` zone loads as before: the field is ignored, the zone carried.

### Fixed

- The erase recipe of [Support tools](docs/guides/support-tools.md) erased the profile when it did
  not load. With one record per player, the recipe is now one call to `eraseAsync`.
- Two stores made with no `services` option (a store of players and a store of worlds) each took
  the whole write allowance of the server. Every instance over one engine now counts against one
  write window and one throttle pause, and shares the memory stores of Studio.
- [Records that are not players](docs/guides/recipes.md#records-that-are-not-players): a world held
  by a server with no player, and [terrain as records](docs/guides/recipes.md#terrain-as-records):
  one record per region in a store renewed every 30 s, the limits of a region record with numbers
  (what fits, with and without compression, and `maxBytes` refusing a region that grows past it),
  and the mining pattern: a mined block and its item wait in a batch of the region held by the
  server only, and one trade commits the region with its players, every 30 s and before a use of
  a mined item, so no save of a player's record can keep an item whose block is still in the
  terrain.
- A server short of budget at shutdown released its records in the order of their names, and a
  release that met a throttle code waited 4 then 8 s before it tried again: a record with a move
  of value could stay locked while records with nothing to lose were released. The releases now
  start with the records that would lose a move of value, then progress, then a lock lifted, and
  try again within a second while the shutdown lasts. Nothing changes for a game.
- [How many records a server can hold](docs/guides/recipes.md#how-many-records-a-server-can-hold):
  the rule, with the numbers measured, for a game that holds a record per region, a region renewed
  every 30 s counting as a third of a record.
- The memory world of `Kura.Testing` gave each store of one server its own write window and
  replaced the first store's `BindToClose`: two stores of one server drew colliding session ids,
  so a trade across them was never applied. They now share one window and every close callback,
  as on a real server.

### Added

- Trades across the stores of one server: `Transactions.create(players, { instances = { worlds,
  chests } })` makes one module over any number of stores (players, worlds, chests, loot tables),
  one call, the same outcomes, one decision store, the first store's. Each step goes to the store
  that declares its operation; a step two stores both declare and both hold is refused with
  `Invalid` (`Ambiguous`), an operation no store declares with `UnknownOperation`. A trade costs
  two writes per participant and two calls on the decision store, whatever its number of items
  ([what a trade costs](docs/transactions.md#what-a-trade-costs), with the patterns that keep a
  game within the write budget). `Kura.Host` gains `instanceName` and `declares(operation)`, for
  modules.
- [Players and worlds](docs/transactions.md#players-and-worlds): what moves value between a player
  and a world (a transaction in one store or across two; the inbox across two instances only
  when they share the store name), what one store for both costs, and the pattern that creates a world and its
  index without an index pointing to no world or a world created twice.

- [Support from an Open Cloud task](docs/guides/support-tools.md#from-an-open-cloud-task): what
  to submit, the 5-minute limit, a write whose result is unknown, and a player who is online.
- `host.checkTarget(id)`, for modules: why an id cannot name the record a call writes into.
- An `Invalid` refusal of an operation or an update that returns a table without a field its
  data had now says which field and what to write
  ([Migrations](docs/guides/migrations.md#adding-a-field)).
- `inbox.send`, `gifts.prepareAsync`, `drops.pickUp`, `transactions.transact` and the calls of
  `orders` answer `Invalid` for an id no player can have (`0`, `1.5`, NaN, a negative id outside Studio, more than
  twelve digits, a number sent as a string, nothing), where they raised or sent value to nobody.
- **What the library changes on its own is visible**, with `debug` off too: each value a plain
  update lowers in production writes an event of the log at the level `warn` (`lowered`), beside
  the one warning per slice.
- `Request.mandatory`: the `allow` hooks are now asked about a credit, a receipt grant and a
  support order too, with `mandatory = true`; the answer is ignored, and a reason given is counted
  (`allow.ignored`).
- The reason `MissingField`: a stored slice that lacks a field of its default inside a nested
  table, without `reconcile` or a step that sets it, is no longer refused as `Corrupt`. Nothing is
  written nor copied to quarantine; Studio and tests also raise it once. A match over every reason
  gains a branch. The question `reconcile` asks about a table of only booleans or numbers is now
  asked in Studio and tests only.
- **`reconcile = true`**, a slice option off by default: a load fills the fields the stored value
  lacks inside nested tables too, from the default, as ProfileStore's `Reconcile`. For a record
  such as `settings` that gains a field later. A `reconcile` slice whose default holds a nested
  table of only booleans or only numbers (the likely table of owned items) warns once when it is
  declared ([Migrations](docs/guides/migrations.md#a-field-inside-a-nested-table-reconcile)).
- `signals.beforeSaveRefused(id, slice, reason)`: a value a `beforeSave` collector handed over was
  refused; the slice kept its value and the save went on.
- `lune run release -- <version>` sets the version of every package at once, and the pages show
  the current one without being edited ([Releasing](CONTRIBUTING.md#releasing)).
- **Store names you choose.** `createStore` takes `storeNames = { world = ..., quarantine = ...,
  own = ... }`: the full names of the stores Kura derives from `storeName` (the records of
  worlds, the copies of records a load refused as corrupt, and a player's slots and member
  records), each used as is, so `.quarantine` no longer costs eleven of the fifty characters. A
  store left out keeps `<storeName>.<kind>`. The switches, the transactions and a shared kind take
  `storeName` in their own settings for their store. Two stores of an instance may not share a
  name. The type is `Kura.StoreNames`; `parseName(name, context)` reads a chosen name back, and
  `generateErasureTemplates(storeNames, chosen)` takes the chosen names by store name.
- `Kura.containsBuffer(value)`: whether a value holds a buffer anywhere, for a slice whose stored
  form must hold none: `validate = function(value) return not Kura.containsBuffer(value) end`.

### Changed

- **`renewSeconds` accepts 10 to 60**, where it accepted 10 to 30: a store of records that are
  cheap to lose, such as the regions of a world whose value moves only through transactions, can
  save once a minute (`createStore({ storeName = "regions", renewSeconds = 60 })`). At 60 s a
  record writes once a minute, a crash loses up to a minute, and a record a crashed server held
  waits about 190 s before another server takes it (its lease is 180 s). A taker now reads a
  stored lease up to 180 s. A store of players keeps 10
  ([options](docs/reference/options.md#renewseconds)).
- **A Roblox value in a slice says what to write instead.** A slice with no serializer that gets a
  `Vector3`, a `CFrame`, any other datatype or an Instance is refused (`Invalid`, or the error of
  its declaration) with `slice "spawn": a Vector3 at position cannot be stored. Keep numbers ({ x =
  1, y = 2, z = 3 }), or give the slice serializer = { ... }`; an Instance is told to save its name
  or an id. The other refusals of a value a data store does not take name the type with `typeof`
  where they said `a userdata`.
- **Documentation.** The pages come in the order a newcomer reads them (Installation, Getting
  started, a new [Cheat sheet](docs/cheat-sheet.md), then the concepts before the guides and the
  modules). Each page opens with an example that runs as is, and each call shows what it answers
  and what it stores in the player's key. [Saving Roblox types](docs/guides/roblox-serializers.md)
  opens with the refusal above, then plain numbers, then a serializer; its module of serializers
  of ten Roblox types to copy is gone (the library ships no format of a Roblox type, and the docs
  no longer hand one out). The rule written in a game with `store.allow` is on
  [Slices and operations](docs/concepts/operations.md#a-rule-in-your-game).
- **The module pages open with the smallest example that runs**, then show what each call
  answers and what the stored record looks like before and after, as JSON (`meta.receipts`,
  `meta.passes`, `meta.orders`, `meta.outbox` and `meta.inbox`, `meta.tx`, a shared key). The
  long sword-for-coins example of [Trades](docs/modules/trades.md) is replaced by a shorter one.
- [Reacting to changes](docs/guides/reacting-to-changes.md) shows ordinary game code on the
  store's signals and hooks: a coin log, a cooldown, cleaning up. A rule of one game, a
  `store.allow` hook, moves to the page of operations. `store.host`, `Kura.plugin` and the types
  of `HostTypes.luau` are internal, outside the 1.0 promise.
- `signals.corrupt` gives a third value: whether the quarantine key holds the raw value now
  (false when the copy failed; the next load tries again).
- The circuit breaker the docs promised for corrupt loads was never built, and is no longer
  promised: each refused load is refused on its own.
- **A load fills only a missing top-level field from the default.** A field the record holds is no
  longer filled inside: an item of `default = { owned = { starter = true } }` the player sold no
  longer comes back at the next load. A field added later inside a nested table needs
  `reconcile = true` on its slice; without it the inferred validator refuses the old record as
  `Corrupt`, and the warning names the option.
- **A `beforeSave` collector's value goes through the checks of `update`**: the `allow` hooks,
  the valuables (a value that lowers an amount is refused in Studio and tests, counted and warned
  of in production), the shape and the size. Before, only the shape and the size were checked.
- **Every store name is checked at `createStore`.** Each name derived from `storeName` is checked
  in its longest form, and one too long fails there with the name and the option to shorten. The
  store of a player's slots and member records is checked with a twelve-digit user id.
- **Studio with no API access fails at once** with `storage = "roblox"`: the load is refused
  with `ReadFailed`, its `detail` `Studio API access is off`, instead of `Timeout` after about
  96 s of retries, and one warning says how to turn access on.
- **Every function that yields ends with `Async`**, as in Roblox, and no other does. Renamed with
  no alias:
  - core: `store.waitForLoad` and `forPlayer(player).waitForLoad` to `waitForLoadAsync`,
    `readPages` to `readPagesAsync` (now in `Kura.internal`), `Pending.await` to `awaitAsync`.
    `bindPlayers` keeps its name: it never yields (it was `bindPlayersAsync` for a while before
    1.0);
  - for modules: `host.save` to `host.saveAsync`, and the `await` and `awaitFor` of a `Gate` to
    `awaitAsync` and `awaitForAsync`;
  - receipts: `process` and `processBound` to `processAsync` and `processBoundAsync`;
  - game passes and switches: `refresh` to `refreshAsync`;
  - trades: `transactions.outcome` to `outcomeAsync`, `sweepTransactions` to
    `sweepTransactionsAsync`;
  - transfers: `Inbox.sweepOutbox` to `sweepOutboxAsync`;
  - orders: `apply`, `hold`, `lift`, `refund` and `list` to `applyAsync`, `holdAsync`,
    `liftAsync`, `refundAsync` and `listAsync`;
  - tools: `placeCloudOrder` and `refundCloudOrder` to `placeCloudOrderAsync` and
    `refundCloudOrderAsync`.
- **Migration steps typed by the game.** What a step reads (`old` of `up` and `move`, `sources`,
  the value `down` gets, the slices `totals` count) is typed `any` instead of `unknown`: annotate
  it with your own type of the old format, `up = function(old: InventoryV1)`, and its fields are
  typed, with completion and an error on a misspelt field. A step returns `unknown` as before, and
  an unannotated step still works. Under the old type solver, declare a list whose steps take
  different types as `local steps: { Kura.Migration } = { ... }`. The `fieldsOf` helper of the
  migrations guide is gone, and the guide is rewritten.
- **The guides show what each call answers and what it stores.** The API reference opens with a
  cheat sheet of the calls a game uses most, each with its answer, checked by a spec. Reading
  data, migrations, recipes, testing, the example game and the reasons show the answer of a call
  and the stored record before and after, from real runs. Deploying a format change shows what
  the player sees with each way, with a timeline. The recipes are grouped by topic, and the two
  Studio recipes moved to Testing and resetting.

### Removed

No alias and no compatibility path: no game ships yet.

- **`category` and `once` of an operation**, and the same fields of the `applied` event. They
  were read by audit only: give them to `Audit.create(store, sink, { category = { ["Shop.buy"] =
  "Shop" }, once = { ["Shop.buy"] = function(args) return args.receipt end } })`, by operation
  name ([Audit](docs/modules/audit-and-switches.md)).
- **The ports `text` and `analytics` of the services**, and `Kura.createRobloxTextFilter`,
  `Kura.TextFilter`, `Kura.FilterContext`, `Kura.FilteredText`, `Kura.Analytics`. The player text
  module and the audit's analytics sink build their adapter over the engine themselves; a test
  gives a fake in their settings (`filter`, `analytics`).
- **What `meta.written` stamped besides `owner`**: the build, the server, the place and the time
  of the last write (100 bytes less in every record). The audit events carry the build and the
  server of each operation. For a plug-in: `stampWritten()` gives `{ owner = false }`, and the
  order tool's `cloudStamp` is gone.
- **The slice field `studio`**: pick the default in Studio,
  `default = if RunService:IsStudio() then STUDIO_DEFAULT else DEFAULT`. A reset puts back the
  default.
- **The option `refuseBuffers`** (instance and slice): a slice refuses buffers in its validator,
  `validate = function(value) return not Kura.containsBuffer(value) end`.
- **Markers** (`marker` on an operation or an action, the zone `meta.markers`, `Duplicate` and
  `TooMany` for markers). A grant a player gets once keeps a field of its slice, checked in `run`
  ([Once per player](docs/concepts/operations.md#once-per-player)).
- **The manifest** (`kura.manifest`, `acknowledgedReset`, `store.checkManifestAsync`):
  `bindPlayers` no longer writes a fixed store at each start. A rename is a line of your code.
  `erasurePatterns(storeNames)` and `generateErasureTemplates(storeNames, chosen?)` take the store
  names of players you used, instead of the manifest and the tester names.
- **`testers`**, the per-player profile override, and the `.t<tester>` part of keys and stores.
  Give a test place or Studio its own `storeName`.
- **The options `freshReadBeforeWrite`, `viewSeconds` and `viewEntries`**: a view is kept 30
  seconds, for 200 records at most, constants of the core.
- **`Kura.advice` and `Kura.Advice`**: the [Reasons](docs/reference/reasons.md) page says what to
  do about each reason.
- **`Kura.noYield` and `Kura.reconcileRecords`**: `Kura.callGame(true, fn, ...)` answers a yield as a
  failure.

## 0.1.0 (2026-12-02)

The first API a game writes against. Nothing is published to a registry, and nothing will be: the
core and each module are packages a game installs from git with pesde, at one tag
([Installation](docs/installation.md)), or from a git submodule.

### The packages

`Kura`, the core (`src`), exports no module. Each module is a package of its own (`modules/<name>`),
installed only by a game that wants it, whose entry gives `create(store, ...)`:
`Receipts.create`, `GamePasses.create`, `Inbox.create` (with `Inbox.sweepOutbox` for a tool),
`Gifts.create`, `Drops.create`, `Orders.create`, `Transactions.create` (with
`Transactions.sweepTransactions`), `Shared.create`, `Switches.create`, `Audit.create` (with
`Audit.createAnalyticsSink` and `Audit.mapEconomyEvents`), `PlayerText.create` and
`RateLimit.create`. The types of a module are named through its entry (`Receipts.ReceiptInfo`).

### The entry

`require(ServerStorage.Packages.Kura)` gives the core:

- **Core**: `createStore(options)`, `createRobloxServices(options?)`,
  `bindPlayers(store, messages?)`, `perItem(items, count)`, `buildName`,
  `parseName`, `erasurePatterns(manifest, testers?)`, `readPages(list, wait, draw)`,
  `noYield(fn, ...)`, `callGame(detect, fn, ...)`, `serializers` and `createRobloxTextFilter`.
- **For modules**: `plugin`, what a module builds on beyond the store and its host (the stored
  record, `readRecord` and `writeRecord`, and the generic helpers of the core). A game never needs it.
- **Types**: `Store`, `Config`, `Slice<T>`, `Valuable<T>`, `Operation<A, R, T>`, `Result<R>`, `Reason`,
  `Pending<R>`, `SaveOutcome`, `Session`, the definitions, the types of the entry `testing`, and
  what a module is built on.

`Kura.loadTesting()` loads a second entry, for a game's own Lune specs:
`createMemoryWorld()` (several servers, one clock, `failNext`, `stop`, `freeze`,
`announceRestart`), `checkDeclarations(declare)`, `checkGameCode(declare, samples?)`, which
calls every function of the game once and fails on a yield or an error, and `snapshot(options)`
and `checkMigrations(options)`, which keep the stored forms of every serializer entry and migration
version and replay them.

### The instance

- `slice(definition)`: `key`, `default`, and optionally `studio`, `validate`, `migrations`, `serializer`,
  `valuables` and the options a slice may set. `valuables` names what a player can buy, trade or
  lose: each function gives an amount or a set of unique ids; write `slice<<T>>` with it. `kind` names the kind of record that holds it (N7).
  `migrations` is an append-only list of steps (`{ label?, up, validate?, down? }`, or a move
  between slices `{ label?, reads, move, totals?, loses? }`, inside one kind of record), and
  `serializer` one serializer or an append-only list of them.
- `retiredSlice({ key, kind?, serializer?, migrations? })`: a slice that left the game, read by the
  moves with the label `"retired"`; its data leaves the record with the next save. `schema()`: the
  newest pair of versions of every slice.
- `read(id, slice)`, `apply(id, operation, args)`, `step(id, operation, args)`,
  `edit(id, slice, edit)`, `applyAll(steps)`, `canMoveValue(id)`: never yield.
- `loadAsync(id, cancelled?, mode?)`, `releaseAsync(session)`, `saveAsync(id)`,
  `teleportAsync(id, send, cancelled?)`: yield.
- `checkManifestAsync()`: the check of the store names at start, which `bindPlayers` makes first.
- `sessionOf(id)`, `observe(bind)`, `allow(hook)`, `setDebug(on)`, `nameOf(id)`, `signals`
  (`loaded`, `saved`, `saveResolved`, `canMoveValueChanged`, `sessionLost`, `released`,
  `applied`), `host` (for modules).

### The slice handle

Every call that takes a function of a slice's data is a method of the handle `slice` returns, so
`data` is typed with no annotation under both Luau type solvers (but `valuables`, a field of the
definition):

- `operation({ name, run, category?, once?, writes? })`.
- `update(id, edit)`, `changed(listener)`, `beforeSave(collect)`.
- `allow(hook)`: `store.allow` asked only about the slice, with the same request and answers,
  among the instance's hooks in the order they were all added.
- `key`, `default`.

### Results and options

- One `Result<R>`: `{ ok = true, value }` or `{ ok = false, reason, detail? }`, with `Reason` a
  closed union of 38 reasons for the core and every module.
- Options at three scopes (instance, slice, operation), each with a safe default: `mode`,
  `writes`, `freezeValues`, `maxBytes`, `refuseBuffers`, `strictUpdates`, `doubleRun`,
  `replayCheck`, `detectYields`, `validateEveryWrite`, `freshReadBeforeWrite`, `debug`,
  `budgetReserve`, `rollout`, `testers`, `acknowledgedReset`. An unknown name is refused when declared. The development checks are always on in Studio and in tests.

### Changed from the earlier drafts

- **Breaking: `codec` is `serializer`** (S4, design 35.6). The slice field is `serializer`, one
  `{ serialize = fn, deserialize = fn }` or an append-only list of them; `Kura.codecs` is
  `Kura.serializers`, the types are `Kura.Serializer<T>` and `Kura.AnySerializer`, the record
  keeps `meta.serializers`, the switch of a pair is `schema.<slice>.serializer<c>.v<m>`, the
  snapshot files are `serializer<n>.json`, and the page "Codecs for Roblox types" is
  [Serializers for Roblox types](docs/guides/roblox-serializers.md). No alias is kept.
- **Breaking: `valuables` replaces `total` and `uniques`.** The handle calls `slice.total(name,
  measure)` and `slice.uniques(list)` are gone. A slice names what a player can buy, trade or lose
  in one optional field of its definition, `valuables = { coins = function(data) return
  data.coins end, swords = function(data) return data.swords end }`: a function that gives a
  number is an amount (lowered only through an operation), one that gives a set of ids
  `{ [string]: boolean }` holds unique items. What it gives on the default fixes its kind, and a
  later call of the other kind refuses the change; a name adds up across slices and keeps one
  kind. `applied` and the audit events report unique ids by valuable name: `uniquesIn` and
  `uniquesOut` are now `{ [name]: { id } }`. Write `slice<<T>>({ ... })` for a slice with
  valuables, so `data` is typed under both solvers. `perItem` is kept, inside `valuables`.
- **Breaking: the library finds the Roblox engine itself.** A game no longer writes
  `createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })`:
  - `createStore(services, config)` is `createStore(options)`, with the services as the
    option `services`. Absent, which is what a game on Roblox writes, the library builds them over
    the engine the script runs on. A spec in Lune passes a memory world's
    (`services = world.server("server-a")`); without it the call raises
    ``no Roblox engine here: pass `services` ``.
  - `bindPlayers(store, services, messages)` is `bindPlayers(store, messages?)`: it uses
    the services of the instance, and a default text for each message the game leaves out.
  - `createRobloxServices(engine, options?)` is `createRobloxServices(options?)`, the engine in
    `options.engine` when a spec hands a fake one. A game calls it only for its sinks:
    `services = Kura.createRobloxServices({ fail = ..., log = ..., count = ... })`.
  - `sweepOutbox(services, locate, limits, place)` is `sweepOutbox(locate, limits, place, services?)`,
    the engine's services when absent.
  - A game that builds ports from the services (switches, audit) reads the instance's,
    `store.host.services`.
- **Breaking: orders are typed calls.** `orders.place(id, request, orderId)` is gone, and with it
  the export `OrderRequest`, whose literal kind one solver widened so a game had to annotate the
  table: `orders.apply(id, orderId, operation, args, from)`, `orders.hold(id, orderId, from)`,
  `orders.lift(id, orderId, from)`, and `orders.refund(id, purchase, operation, args, from)` in
  place of `refund(id, { purchase, operation, args, by })`. `operation` is the handle the slice
  gave, so `args` is checked against it; `from` is `{ by, note? }` (the export `OrderSender`).
  The stored order and the order tool over Open Cloud are unchanged.
- `store.operation`, `store.update`, `store.changed` and `store.beforeSave`
  are gone: they are methods of the slice handle.
- `totals` and `uniques` left the slice definition; what is value is now its `valuables` field.
- An operation handle has a required `sample` field that only carries its types.
- The modules are no longer required by their internal paths.
- "Freeze" names only the immutability of values. The state in which value may not move, because
  this server's ownership is not confirmed, has words of its own: `canMoveValue(id)` (and
  `host.canMoveValue(session)`), the signal `canMoveValueChanged`, the plug-in hook `moveBlocked`,
  the reason `NotConfirmed`, the log step `canMoveValue` (outcomes `Yes` and `No`), the receipts
  counter `receipts.refused.notConfirmed`, the switches setting `blockMovesWhenUnreadable`, and
  the concept page [When value can move](docs/concepts/moving-value.md).

### Added after the first draft of 0.1.0

- **Shared data: guilds and counters** ([module page](docs/modules/shared.md), design 34).
  `createShared(store, { kind, default })` gives a value several servers write at once,
  in a key of its own with no lease: a guild, a global counter, a custom leaderboard. Its
  operations are pure and run inside the write; each is applied once per writer and sequence
  number. `applyFor(userId, sharedId, operation, args)` goes through an intent in the player's
  record and is exactly once; `withPlayer(operation, { take, give, giveBack })` moves coins or
  items with it, whole. `apply(sharedId, operation, args)` is at most once, from the server.
  `read`, `readAsync`, `forget`, `forgetAsync` and `eraseAsync` complete it; the options are
  `maxBytes`, `maxWriters`, `flushSeconds`, `readSeconds`, `maxPending` and `maxIntents`. An
  `unlocked` instance refuses it.

- **The request budget.** With the `Enum` global given to `createRobloxServices`, the library
  reads the budget of the server and keeps its own writes within a share of what the players
  bring; `budgetReserve` (0.5 by default) is the share left to the game. Under pressure a
  periodic save waits up to 20 seconds, never longer. `saveAsync` is limited to six a minute for
  one record and answers `Failed`, with nothing sent, past that.
- **An announced restart** (`ServerRestartScheduled`): every record is saved at the announcement
  and again shortly before the announced time. Nothing is closed early.
- **Teleports**: `bindPlayers` loads the record again on `TeleportInitFailed`; a teleport answers
  `Busy` when a transaction of the player is still undecided after a few seconds.
- **Receipts**: `processBound` for `BindReceiptHandler`, `products()` for its filter, and the
  option `retrySaves`. **Game passes**: a permanent good only on a pass that was bought.
- **Sizes**: a record over 3 MiB of declared slices refuses the edit that grows it (`TooLarge`),
  a record that would pass the limit of a key is not sent, and a record over 1 MiB is reported.
- **Naming**: testers isolated by configuration, the manifest of store names checked at start,
  and the key patterns for automatic erasure.
- **Plain updates in `applyAll`** (A19): `edit(id, slice, edit)` builds an update step, mixed
  with operation steps in one all or nothing change, with every rule of `update`. `Step` is now a
  union tagged by `kind`; a transaction takes `OperationStep` only. `changed` fires once per
  slice for the whole change, where two steps on one slice used to tell it twice.
- **Views** (version 8 of the requirements, A17): `viewAsync(id)` reads a record without a
  session, for a profile card, a public inventory or the visit of an absent player. One read of
  the key, never a write; decoded and migrated on a frozen copy, typed per slice through
  `view.read(slice)`; `held` says another server holds it. Kept 30 seconds for 200 records, one
  read for the calls in flight, `Limited` before it could delay a load. New reason `ReadFailed`;
  options `viewSeconds`, `viewEntries`, `viewReadsPerMinute`; type `View`.
- **Several records per player** (version 8): `kinds` declares save slots and member records, and
  `slice({ kind })` the slices each holds. `createRecordAsync`, `deleteRecordAsync`, `listRecords`,
  `listMembers`, `idOf` and `subjectOf`; `loadAsync` of a slot needs its profile here and a ready
  entry in the index. They live in the player's own store, `<game>.own.<env>.v<n>.u<userId>`,
  erased by one data store template (`generateErasureTemplates`); `reconcileRecords` compares a
  listing with the index. New reasons: `WrongKind`, `NotListed`, `TooMany`. A data store port may
  offer `RemoveAsync`, which a deletion needs.
- **Studio without API access** (A18): the option `storage`, `"auto"` by default. In Studio one
  probing read at the start of the instance; when its error says Studio has no access to the data
  stores, the server keeps its records in memory stores until it stops, warns once with the
  cause and logs an event `storage`. `store.storage()` answers `"roblox"`, `"memory"` or
  `"probing"`. `"roblox"` refuses the fallback, `"memory"` asks for it; a live server never uses
  memory stores. Types `StorageState` and `StorageOption`.
- **What a change answers** (A22): `apply` answers `data`, the value it left in its slice, frozen
  and typed; `applyAll` answers `data`, the value of each step's slice. `Operation<A, R, T>`
  carries its slice's type (T defaults to `any`, so `Operation<A, R>` still names any operation).
  A listener of `changed` gets the operation's arguments after its name, and an `applied` event
  carries `args` and `data`. `slice.observe(watch)` gives the slice's value in every record held,
  then each new value.
- **Which step refused** (A19): a refusal of `applyAll` carries `step`, with its index, its
  operation, its slice and a `cause` typed by what refused it. Types `StepsResult`,
  `StepRefusal`, `StepCause`, `ApplyResult<R, T>`.
- **Waiting for a record** (A23): `waitForLoad(id, maxSeconds?)` yields until the record is held,
  or answers why not; the reason `Left`, which a match ended by `exhaustiveMatch` must now handle.
- **Calls bound to a player** (A24): `forPlayer(player)` gives `read`, `apply`, `step`, `edit`,
  `applyAll` and `waitForLoad` for that player's profile. Type `PlayerHandle`.
- **Receipt handlers** (T5): `handle` and `handleWith` return the function that removes the
  handler, and binding a product again replaces its handler with a warning, where it raised.
- **Operations with no arguments** (A25): `slice.action({ name, run = function(data) ... end })`,
  applied as `apply(id, action)` with no dummy argument, typed under both solvers.
- **Once per record** (A26): an operation's `marker(args)` names a marker the record keeps once
  it applied; a second application, on any server, is refused with `Duplicate` and the name.
  Kept in a zone `markers` of the record, so a game that uses markers has no slice by that name.
- **The last word before a save** (A27): `store.beforeSave(function(id, last) ... end)` runs
  before each save of a held record, through the normal calls; `last` marks the save that ends
  the session. A slice's `beforeSave` collector now fires `changed` for the value it replaces.
- **Reset and erase** (A28, X5): `resetAsync(id)` puts one record back to its defaults, through its
  session or a quiet load, refused with `Held` while another server holds it; `eraseAsync(id)`
  fences one record with the erasure mark and removes its key. The zones survive a reset.
- **Where a record stands** (A29): `state(id)` answers `"None"`, `"Loading"`, `"Held"`,
  `"Teleporting"` or `"Releasing"`, and while loading what the load waits for (`"Reading"`,
  `"Waiting"`, `"Resolving"`). Types `RecordState` and `LoadPhase`.
- **Why a session ended** (A30): `released` gives a third value, the `EndReason` (`"Left"`,
  `"Released"`, `"Shutdown"`, `"Teleported"`, `"Requested"`, `"Replaced"`, `"Erased"`,
  `"LoadStopped"`), and a `beforeSave` hook gets it with `last`. `releaseAsync(session, reason?)`
  takes `"Left"` or `"Released"`; `bindPlayers` gives `"Left"`. A function stored where
  `(Session) -> SaveOutcome` is expected now needs a wrapper under LuauSolverV2.
- **The shutdown, told to the game** (E4): `store.closing()` and `signals.closing`, fired once
  when the shutdown begins, before the plug-ins and the releases, so a game stops starting a shop
  or a trade that would be refused with `"Closing"`.
- **Corrupt records** (I4): a load refused as `Corrupt` copies the raw value once to a quarantine
  key (store `quarantine`) and fires `signals.corrupt(id, detail)`; the record's key is never
  written. `readQuarantineAsync(id)` reads the copy, `repairCorruptAsync(id, record)` puts a fixed record
  back, and `eraseAsync` now removes the copy too. Type `QuarantineCopy`.
- **Gifts bought for another player** (A33): `createGifts(store, receipts, inbox)`. `gifts.prepareAsync(giver,
  receiver, product)` saves the receiver in the giver's record before the prompt, and
  `gifts.product(productId, transfer, argsOf)` sends the gift through the inbox when the receipt
  comes, once. Type `Gifts`.
- **Recipes**: perks granted and taken back, with a checked example.
- **Recipes**: cooldowns kept in the record, refused with `Limited` by an `allow` hook, with `peek`
  and `clear`, and a checked example.
- **Export a player** (X5): `exportAsync(userId)` answers every record of a player, read only,
  each slice in its stored form, for a data-access request. Types `PlayerExport`,
  `ExportedRecord`, `ExportStatus`.
- **Versions and restore** (X2): `listVersionsAsync(id, fromMs?, toMs?)` lists a record's versions,
  and `restoreAsync(id, atMs, options?)` brings one back through a quiet load and a release,
  refused while any server holds the record. The data store port gains `listVersions` and
  `versionAt`, and the memory world keeps versions by the hour. Types `RecordVersion`,
  `RestoreOptions`, `VersionInfo`; `failNext` takes `ListVersionsAsync` and `GetVersionAtTimeAsync`.
- **Port types** (A8): the entry exports `DataStores`, `DataStore`, `Transform`, `KeyInfo`, `Tasks`,
  `Server`, `PlayersPort`, `TeleportResult`, `BudgetPort`, `RequestType`, `Json`, the log types,
  `RobloxEngine`, `RobloxOptions` and `LoadMode`: a game's own stores need no require under `core/`.
- **Late slices** (A15): a slice declared after the first load, the first view or `bindPlayers`
  raises `late slice: "<key>" at <line> is declared after <what> at <line>`. `bindPlayers` now
  seals the declarations before any player arrives, so such a slice fails in every server.
- **Players in the memory world** (A8): `world.players(jobId)` drives the players port the
  services of each server now carry (`join`, `leave`, `failTeleport`, `kicks`, `present`), so
  `bindPlayers` runs in a game's Lune specs. Type `PlayersStage` in the testing entry.
- **Environments** (N3): the set `production`, `staging`, `test`, `studio` stays closed, since
  each name is a class the library acts on. [Options](docs/reference/options.md#what-is-not-an-option)
  shows how a game with several deployments names them, in `game` or in separate experiences.
- **What a game knows of a record** (A31): `loaded` fires with `isNew`, true for the first player
  session of the record only, and its count of sessions; `info(id)` answers them for a record held
  here with `created` and `updated`, the service's times. Type `RecordInfo`. A listener of `loaded`
  that takes only the id still works.
  `info` also gives the record `format`, the `versions` and `serializers` of each slice, and the
  `userIds` and `metadata` of the key info, read only.
  A view carries the same `info`; for a record another server holds, `info.holder` names that
  server's job id, its place and since when, read only. Type `RecordHolder`.
- **The time away** (A20): `info(id)` gives `awaySeconds`, the time since the player's previous
  session last saved, measured with the stamps of the data store service and never a server's
  clock, so servers whose clocks differ agree; with `loaded` and `lastOwnerWrite`, the two stamps
  it comes from. Over the true time away by one renewal period at most, never under; `nil` on a
  first session, after a session of an older build, for a quiet load and in the `unlocked` mode.
  Every write of the library carries the stamp of the last owner save into the zone `meta.clock`,
  and a save of a player's session is marked `written.owner`. The recipe "Offline earnings" now
  pays `awaySeconds` instead of comparing `os.time` with a stored date. The order tool over Open
  Cloud folds too, from the `revisionCreateTime` of the entry it read.
- **Health of the data stores** (A32): `store.health()` answers `"Healthy"`, `"Degraded"` or
  `"Outage"` from the data store calls of the core and the request budget, and
  `signals.healthChanged` tells each change. Type `Health`.
- **The game's sinks** (X3): `createRobloxServices(engine, { fail = ..., log = ... })` sends the
  errors the library catches and the events of the log to the game's own logger, as `count` sends
  the counters; absent, they are printed as before.
- **What a game sees of its saves** (A32): `store.saveInfo(id)` answers `savedAt`, `outcome`,
  `dirty` and `bytes` for a record this server holds, read only. Type `SaveInfo`.
- **Withdrawing a transfer** (T3): `inbox.withdraw(id, key)` takes back a transfer of
  `outgoing` that has not left its sender and gives back its debit; the send settles as
  `"failed"` with the new reason `Withdrawn`. Refused with the new reason `TooLate` once its
  delivery started, so a transfer is credited once or given back once, never both.
- **Watching a pass** (T7): `passes.observe(userId, name, listener)` calls
  `listener(status, active)` at once, then each time either changes for that player: after each
  check and at the end of the session. `refresh` now tells those listeners too.
- **Orders** (T3, X4, T6; design 33.1): `Kura.createOrders(store, config?)` adds an
  order to a player's record from any server, with no session and no lock:
  `orders.place(id, { kind, by, operation?, args?, note? }, orderId)`. The owner applies each
  order once, at the next load or its next save: `apply` runs a named operation (`applied`
  fires with the new `origin` `"order"`, and no `allow` hook is asked), `hold` stops value moving
  out of the record (`canMoveValue` false, the new reason `OnHold`) and nothing else, `lift` ends
  it. `orders.refund(id, { purchase, operation, args?, by })` is the order a refund ends as, one
  per purchase, refused with the new reason `NotGranted` when the record never granted that
  purchase. `orders.list(id)` reads the orders pending, those the owner refused with their
  reason, and the hold. The recipe "An admin gives coins" now places an order.
- **Getting started** is a tutorial in seven runnable steps; the whole example game has its own page
  ([The example game](docs/guides/example-game.md)), and teleports are a recipe.
- **Orders from outside the game** (design 33.1): `lune run order -- <universeId> <store>
  <userId> <operation> <argsJson> <orderId>` places the same order through the data store API of
  Open Cloud, for a support bot, a web service or the refund webhook's endpoint, with the same
  transform and the same answers; `placeCloudOrder` and `refundCloudOrder` (`tools/orders`) are
  the functions behind it for a game's own Lune tool. The write is conditioned on the etag it
  read, never a blind set, and keeps the key's user ids and attributes. The API key comes from
  `ROBLOX_API_KEY` or `--api-key` and is never printed.
- **`applied` says where a change came from**: the event carries `origin`.
- **What the library stores in a record** ([Sessions](docs/concepts/sessions.md#what-the-library-stores-in-your-record)):
  every field it writes besides the game's slices, its bound and the requirement that needs it,
  with the sizes `lune run overhead` measures: 445 bytes in a fresh record of the core, 714
  after a typical hour with receipts, gifts and an order, 431 KiB (10.5 % of a key) with every
  module on and every bound full. Nothing stored changes.
- **The documentation site** has a new home page and a look close to VitePress, still built by
  MkDocs Material from `docs/` in place.

### A smaller worst case of the record

`lune run overhead` now measures 456 bytes in a fresh record of the core, 739 after a typical
hour, and 158 KiB (3.8 % of a key) for the worst case, down from 431 KiB.

- **The inbox forgets old partners** (design 11.3, "Bounded memory"): `sent` keeps the 20 most
  recent targets and `applied` the sources heard from in the last 30 days, at most 200, each
  behind a floor stored in the new zones `sentFloor` and `appliedFloor`. New options of
  `createInbox`: `sentKept`, `appliedMaxPartners`, `appliedKeepSeconds`, `parkedMaxEntries`.
  A deposit of a forgotten source at or below the floor is refused with the new reason `TooOld`:
  the entry stays in the sender's outbox and its `Pending` settles with that reason. A `match`
  over `Reason` ended by `exhaustiveMatch` needs the new branch.
- **`parked` keeps 50 entries**: a credit refused when it is full waits in the inbox.
- **Sequence numbers follow the time of the send** in milliseconds, and a stored transfer entry
  holds only `after`, the operation, its arguments and its non-empty `amounts` and `uniques`.
- **`sweepOutbox(locate, limits, source, given?)`** takes the record's name and locates its
  place itself.
- **Orders**: 500 bytes an order (was 2000), and `ordersRefused` keeps only the kind, the sender,
  the operation, the reason and the time of each refusal.
- **Markers and the ground**: a record keeps 200 markers and 50 items on the ground (`maxItems`
  of `createDrops`); past them an operation answers `TooMany`, with the marker's name or
  `ground` as detail.

### Refusing unknown slices (A21)

- One opt-in option, `unknownSlices` on the instance, `"keep"` (default, unchanged) or
  `"refuse"`. A load of a record that holds a slice the build does not declare then answers the
  new reason `UnknownKeys`, with the slice, before the lock; nothing is written. A `match` over
  `Reason` ended by `exhaustiveMatch` needs the new branch.
- `Testing.checkMigrations` takes the same option: an old sample that holds a slice the build no
  longer declares fails there, with the slice.
- A game that wants the fields of one slice closed gives it a strict `validate`: see the recipe
  "A strict shape for a slice".
- The "Daily reward" recipe takes its day from the stamp of the data store service
  (`info.loaded`), not from `os.time()`.

### Removed before 1.0

- `unknownFields` (instance and slice) and the slice field `optional` (A21, field part), with
  `Testing.checkMigrations`'s `fields` option: they restated in strings what the Luau type says,
  which no tool checks. A slice that must refuse a field it does not declare has a strict
  `validate` (it refuses the load as `Corrupt` or `MigrationFailed`, never resets).
- `meta.clock.epoch` (A20): it only detected a build older than A20 writing between two sessions.
  `meta.clock.ownerWrite` and `written.owner` stay. The time away is absent on a first session
  or when no owner write was folded.

### Trades and dropped items ready to use

- **`createTransactions(store, config?)`** takes the instance, like every other module, and
  `config` is optional. The decisions go to a store the library keeps: a data store of the
  instance, `<game>.decisions.<env>.v<n>`, through the storage the instance chose; a game no
  longer writes a `DecisionStore`, and may still pass one as `config.decisions`.
- **`transactions.step(id, operation, args)`** checks `args` against what the operation takes,
  under both type solvers.
- **Dropped items**: `drops.kind` gives a `Kind<A>`, and `drops.drop(id, kind, item, args)` checks
  `args` against what the `drop` and `restore` operations of the kind take.
- The plug-in interface names a store of a module (`host.storeName(kind)`).
- Recipe: a two-player trade window ([Trades](docs/modules/trades.md#recipe-a-trade-window)).

### Switches, audit, player text, `rateLimit`, `unlocked` and the renewal period ready to use

- **`createSwitches(store, config?)`** and **`createAudit(store, sink, config?)`** take
  the instance and run on its services: the switches read the store the naming of the instance
  gives the kind `switches`, the audit its clocks, tasks and reports. No `ports` argument any more.
- **`createAnalyticsSink(store, config?)`** logs to the `AnalyticsService` of the services,
  or to `config.analytics`; **`createPlayerText(store, config?)`** filters with the
  `TextService` of the services, or with `config.filter`. `createRobloxServices` builds both.
- A server that cannot read the switches during a two-step rollout keeps the last pair of versions
  it wrote, and refuses moves of value until a read succeeds (scenario `switchesUnreadable`).
- **The option `renewSeconds`**, 10 by default, accepted from 10 to 30: the renewal period, from
  which the lease, the stretch of a save waiting for the budget, the lead of a save before an
  announced restart and the load timeout follow. `createStore` raises on another value. A
  record now keeps the lease of its holder (`owner.lease`), and a server waiting for a record waits
  the longer of its own lease and that one, so servers of two periods can run side by side during
  an update ([options](docs/reference/options.md#renewseconds)).
- The `unlocked` mode is ready to use: a case of the core suite on live servers loads a record
  of it written by another server.

### Fixed

- A release waits for a slice a trade reserves up to one renewal period, while it keeps 10 s for
  its write, instead of 5 s: on a slow data store a trade prepared just before a shutdown was
  decided after the release had gone, and the record was written still prepared (the next server
  resolved it; nothing was lost). A teleport waits the same way.
- Audit: the events of a trade decided while its players release at a shutdown were dropped; they
  now leave as each session of the shutdown ends.
- Gifts: a record erased and created again restarted the numbers of its pairs at 1, and a player
  who had received from the old record dropped the gifts of the new one as already applied. The
  numbers of a pair now start at the creation time of the source key, and an entry stores the
  number it follows. Entries written before keep working.
- `eraseAsync` and `restoreAsync` answered `Busy` for ever for a player who had once traded: the
  outcomes the transactions zone keeps were read as value on its way. Only a pending transaction is.
- `Testing.checkDeclarations` refuses a slice named like a zone of the orders (`orders`,
  `ordersDone`, `ordersRefused`, `hold`), transactions (`tx`) and gifts (`giftIntents`) modules,
  as it did for the other modules: such a slice failed later, when the module was turned on.
- A view of a slot or a member record decodes only the slices of its kind, as its load does,
  instead of filling the slices of the profile from their defaults.

- Game code that yields where the library calls it is stopped where it yields: its thread is
  closed, so the rest of it never runs. That holds for every operation, edit, validator, serializer,
  migration, total, collector, listener of any signal, binder, plug-in hook and receipt grant.
- Receipts: a grant that yields or raises answers `NotProcessedYet`. If it had already changed the
  data, its purchase id is kept with what it changed, so a receipt asked again never grants twice.
- A release asked for while a teleport is saving no longer sends the player.
- A record loaded again for a player who left meanwhile is released.
- A value nested too deep is refused at the edit, not at every later save.
- Only tables frozen whole are trusted by the caches of values; a cyclic edit is refused.
- Receipts: a grant whose only change is a gift (`handleWith` and `inbox.send` with an empty
  debit) keeps its purchase id when it then fails, and the save `inbox.send` asks during the
  grant waits for the purchase id, so the gift and its purchase id always leave in one write.
  `host.within` takes a `settle` callback, run before any save takes its snapshot, and answers
  the `Failure` instead of a text.
- The request budget no longer raises when a second leaves its window between two readings of
  the clock (a periodic save stopped renewing), and every instance made over the same services
  counts against one allowance for the server.
- `bindPlayers` runs one load at a time per player: it waits for a reload of the library instead
  of racing it, releases a departed player's record only when the library reloaded it (never a
  session the game loads itself), loads nothing on `TeleportInitFailed` with `IsTeleporting`,
  and kicks nobody for a load answered `Cancelled`. The `teleportFailed` port of the services
  now gives the `TeleportResult` by name. `host.reloading(id)` is new.
- The manifest of store names no longer refuses a production start for a tester override with
  its own data version, or for a second place that names its stores by place.
- A slice whose value is a string is measured once for the size of the record, not at every
  edit of another slice.
- Game passes: `argsOf` runs through the yield check, and a grant the library refused is tried
  again while the player stays.
- The same restart announced again saves nothing again.
- Transactions: a participant whose release waits for its reserved slices while the decision
  comes is released with the outcome. An abort is recorded and its pending state dropped; the
  steps of a commit are applied, also on a server that closes. No record leaves its server still
  prepared for a transaction that server decided, so its decision key can be removed.
  `host.steps` in mode `"decided"` now asks only the time of the lease, not whether the session
  releases or the server closes.
- `restoreAsync` to a time after the key's last write, a restore to now, answered `Invalid` on the
  real service: `GetVersionAtTimeAsync` misses a version for up to a second after its write. The
  key itself is that version, so the restore now reads it. A restore of an erased key to a time
  after its removal answered `Invalid` too, and now answers `Erased`: the key is read first, so a
  key that holds nothing, one never written included, answers `Erased` unless `notErased`. The
  memory world's `versionAt`, like the service, sees a version only a second after its write.

### Changed in the stored format

- **The zone `meta.clock`** (A31) keeps the count of sessions, written by the write that takes a
  record and carried by every other. A record from before it counts from its epoch. No plug-in may
  name a zone `clock`.
  It also keeps the session that took the record last, with its place and date (`clock.holder`).
- **Record format 2** (requirements version 9, design 30): the record keeps one migration version
  and one serializer version per slice, `meta.versions` and `meta.serializers`, each omitted at 0, instead of
  the list of migration names. A record of format 1 is refused as `Corrupt`: before release the
  rule is that outdated data is wiped, so change the data version (`dataVersion`) of a game in
  development. Nothing is converted.
- **Migrations are a list per slice**: a step has no `name` any more, its position is its version,
  and its optional `label` names it in errors (`slice "inventory" step 2 ("coinsRenamed")`). A load
  runs the steps above the stored version, on a copy, all or none; a version above the list
  answers `NewerData` before the lock. A new player starts at the last version and runs no step.
- **A serializer may be a list**: one serializer is version 1; a list is append only, saves write with its
  last entry, and a load decodes with the entry of the stored version. `Kura.AnySerializer` is the
  type of an entry; annotate each entry with it (the old solver takes the type of the first entry
  for a list written inline).
- **`rollout`**, an option of the instance: `"atOnce"`, the default, writes every slice at the end
  of both its lists. `"twoStep"` (with the switches module) writes each slice in the newest pair of
  versions whose switch `schema.<slice>.serializer<c>.v<m>` is on, through the `down` of the steps above
  it, so the previous build reads every record until a tool switches the new pairs on; a `down`
  that fails writes the newest pair and is reported ([Deploying a format
  change](docs/guides/deploying-a-format-change.md)). The bench runs it in the scenario
  `twoStepRollout`: two builds on the same records through the switch off, on, the old servers
  drained and a rollback, with no breach over 10 seeds ([bench](docs/bench.md#the-two-step-deployment)).
- **Removed: `recordMigration` and the type `RecordMigration`.** Moves of data between slices are
  steps of the slice that receives them.
- **Moves between slices** (part 2): a step `{ reads = { <slice> = "<label>" }, move = ... }` of
  the receiving slice gets each source right after its labelled step; the source's next step drops
  what moved. Every step of every slice runs in one order computed from the declarations, checked
  once every slice is declared, at the first load or in `checkDeclarations`: an unknown slice or
  label, a label on the last step of its slice, a move of its own slice, a cycle, or a move with no
  `totals` into a slice that declares totals is an error in Studio and tests, and refuses every
  load with `MigrationFailed` on a live server. A slice declared after the first load raises.
- **`retiredSlice`** renames and merges: the retired slice is read with the label `"retired"`, its
  data leaves the record with the next save, and its migration version is kept one above its list
  so an older build refuses the record. A transaction an older build prepared on the old key
  still applies on the slice that received it.
- **`schema()`**: the newest pair of versions of every slice, with the name of its switch.
- **Removed: the ten serializers of Roblox datatypes** (part 3): `serializers.vector2`, `vector3`, `cframe`,
  `color3`, `udim`, `udim2`, `enum`, `dateTime`, `numberRange` and `brickColor`. The library keeps
  `record`, `array`, `map`, `bytes`, `compact` and `plain`. The same code, with the same stored
  forms, is the page [Serializers for Roblox types](docs/guides/roblox-serializers.md): copy its module
  into the game (`robloxSerializers.vector3(Vector3.new)` for `serializers.vector3(Vector3.new)`), and the
  records the old serializers wrote decode as before.
- **The snapshot test and `checkMigrations`** (part 3), in the testing entry:
  `Testing.snapshot(options)` keeps the stored form of the samples of every slice under each serializer
  entry and at each migration version in the game's repository, and fails on an entry edited,
  removed or swapped; `Testing.checkMigrations(options)` loads every kept sample through the
  current build, and writes each loaded value back in every older pair the files show and loads
  it again, so a `down` that loses something fails. The game hands in its file and JSON functions ([Studio and
  testing](docs/guides/studio-and-testing.md#snapshots-and-past-records)).

### Fresh start on join, and a smaller entry (design 35.4, 35.5)

- **`freshOnJoin`**, an option of the store (A34): a player who joins starts from the defaults of
  every slice, and keeps what they do across teleports between the game's servers. The game sets
  it where it wants it: `freshOnJoin = game.PlaceId == DEV_PLACE_ID`. The load that takes the
  profile clears its slices in the key, unless a teleport released it; a slot or a member record
  follows the profile this server holds. Refused with `mode = "unlocked"`.
- **Removed: `exhaustiveMatch` from the entry.** A game that ends its matches with it writes the
  three lines of [Reasons](docs/reference/reasons.md#handling-a-reason) itself.

### Known limits

- The renewal period is a constant (10 seconds), not an option.
- Audit, switches, player text and the `unlocked` mode are written and tested on the core, and
  still hardening.
- No game with players has run on the library yet.
