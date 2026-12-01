# Changelog

What changes for a game that uses the library. The requirements have their own changelog in
[`docs/requirements.md`](docs/requirements.md#changelog).

## 0.1.0 (unreleased)

The first API a game writes against. Nothing is published to Wally or pesde yet: install it as a
git submodule ([Getting started](docs/getting-started.md)).

### The entry

`require(ServerStorage.PlayerData)` gives everything a game uses:

- **Core**: `createPlayerData(services, config)`, `createRobloxServices(engine, options?)`,
  `bindPlayers(playerData, services, messages)`, `perItem(items, count)`, `exhaustiveMatch(reason)`,
  `buildName`, `parseName`, `erasurePatterns(manifest, testers?)`, `readPages(list, wait, draw)`,
  `noYield(fn, ...)` and `callGame(detect, fn, ...)`.
- **Modules**, each created on the instance: `createReceipts`, `createGamePasses`, `createInbox`,
  `createDrops`, `createTransactions`, `createSwitches`, `createAudit` with `createAnalyticsSink`
  and `mapEconomyEvents`, `createPlayerText` with `createRobloxTextFilter`, and `codecs`. For
  tools: `sweepOutbox` and `sweepTransactions`. The entry is the only way to load a module.
- **Types**: `PlayerData`, `Config`, `Slice<T>`, `Operation<A, R>`, `Result<R>`, `Reason`,
  `Pending<R>`, `SaveOutcome`, `Session`, the definitions, and what each module returns.

`require(PlayerData.testing)` is a second entry, for a game's own Lune specs:
`createMemoryWorld()` (several servers, one clock, `failNext`, `stop`, `freeze`,
`announceRestart`), `checkDeclarations(declare)` and `checkGameCode(declare, samples?)`, which
calls every function of the game once and fails on a yield or an error.

### The instance

- `slice(definition)`: `key`, `default`, and optionally `studio`, `validate`, `migrations`, `codec`
  and the options a slice may set.
- `recordMigration(definition)`.
- `read(id, slice)`, `apply(id, operation, args)`, `step(id, operation, args)`, `applyAll(steps)`,
  `canMoveValue(id)`: never yield.
- `loadAsync(id, cancelled?, mode?)`, `releaseAsync(session)`, `saveAsync(id)`,
  `teleportAsync(id, send, cancelled?)`: yield.
- `checkManifestAsync()`: the check of the store names at start, which `bindPlayers` makes first.
- `sessionOf(id)`, `observe(bind)`, `allow(hook)`, `setDebug(on)`, `nameOf(id)`, `signals`
  (`loaded`, `saved`, `saveResolved`, `canMoveValueChanged`, `sessionLost`, `released`,
  `applied`), `host` (for modules).

### The slice handle

Every call that takes a function of a slice's data is a method of the handle `slice` returns, so
`data` is typed with no annotation under both Luau type solvers:

- `total(name, measure)`, `uniques(list)`: what is value, declared before the first load.
- `operation({ name, run, category?, once?, writes? })`.
- `update(id, edit)`, `changed(listener)`, `beforeSave(collect)`.
- `key`, `default`.

### Results and options

- One `Result<R>`: `{ ok = true, value }` or `{ ok = false, reason, detail? }`, with `Reason` a
  closed union of 38 reasons for the core and every module.
- Options at three scopes (instance, slice, operation), each with a safe default: `mode`,
  `writes`, `freezeValues`, `maxBytes`, `refuseBuffers`, `strictUpdates`, `doubleRun`,
  `replayCheck`, `detectYields`, `validateEveryWrite`, `freshReadBeforeWrite`, `debug`,
  `budgetReserve`, `testers`, `acknowledgedReset`. An unknown name is refused when declared. The development checks are always on in Studio and in tests.

### Changed from the earlier drafts

- `playerData.operation`, `playerData.update`, `playerData.changed` and `playerData.beforeSave`
  are gone: they are methods of the slice handle.
- `totals` and `uniques` left the slice definition, where they are now refused: declare them with
  `slice.total` and `slice.uniques`.
- An operation handle has a required `sample` field that only carries its types.
- The modules are no longer required by their internal paths.
- "Freeze" names only the immutability of values. The state in which value may not move, because
  this server's ownership is not confirmed, has words of its own: `canMoveValue(id)` (and
  `host.canMoveValue(session)`), the signal `canMoveValueChanged`, the plug-in hook `moveBlocked`,
  the reason `NotConfirmed`, the log step `canMoveValue` (outcomes `Yes` and `No`), the receipts
  counter `receipts.refused.notConfirmed`, the switches setting `blockMovesWhenUnreadable`, and
  the concept page [When value can move](docs/concepts/moving-value.md).

### Added after the first draft of 0.1.0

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
- **Several records per player** (version 8): `kinds` declares save slots and member records, and
  `slice({ kind })` the slices each holds. `createRecordAsync`, `deleteRecordAsync`, `listRecords`,
  `listMembers`, `idOf` and `subjectOf`; `loadAsync` of a slot needs its profile here and a ready
  entry in the index. They live in the player's own store, `<game>.own.<env>.v<n>.u<userId>`,
  erased by one data store template (`generateErasureTemplates`); `reconcileRecords` compares a
  listing with the index. New reasons: `WrongKind`, `NotListed`, `TooMany`. A data store port may
  offer `RemoveAsync`, which a deletion needs.

### Fixed

- Game code that yields where the library calls it is stopped where it yields: its thread is
  closed, so the rest of it never runs. That holds for every operation, edit, validator, codec,
  migration, total, collector, listener of any signal, binder, plug-in hook and receipt grant.
- Receipts: a grant that yields or raises answers `NotProcessedYet`. If it had already changed the
  data, its purchase id is kept with what it changed, so a receipt asked again never grants twice.
- A release asked for while a teleport is saving no longer sends the player.
- A record loaded again for a player who left meanwhile is released.
- A value nested too deep is refused at the edit, not at every later save.
- Only tables frozen whole are trusted by the caches of values; a cyclic edit is refused.

### Known limits

- The renewal period is a constant (10 seconds), not an option.
- Trades, dropped items, audit, switches, player text and the `unlocked` mode are written and
  tested on the core, and still hardening.
- No game with players has run on the library yet.
