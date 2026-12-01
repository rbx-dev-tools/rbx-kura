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
  `buildName`, `parseName`.
- **Modules**, each created on the instance: `createReceipts`, `createInbox`, `createDrops`,
  `createTransactions`, `createSwitches`, `createAudit` with `createAnalyticsSink`,
  `createPlayerText` with `createRobloxTextFilter`, and `codecs`.
- **Types**: `PlayerData`, `Config`, `Slice<T>`, `Operation<A, R>`, `Result<R>`, `Reason`,
  `Pending<R>`, `SaveOutcome`, `Session`, the definitions, and what each module returns.

`require(PlayerData.testing)` is a second entry, for a game's own Lune specs:
`createMemoryWorld()` (several servers, one clock, `failNext`, `stop`, `freeze`) and
`checkDeclarations(declare)`.

### The instance

- `slice(definition)`: `key`, `default`, and optionally `studio`, `validate`, `migrations`, `codec`
  and the options a slice may set.
- `recordMigration(definition)`.
- `read(id, slice)`, `apply(id, operation, args)`, `step(id, operation, args)`, `applyAll(steps)`,
  `canMoveValue(id)`: never yield.
- `loadAsync(id, cancelled?, mode?)`, `releaseAsync(session)`, `saveAsync(id)`,
  `teleportAsync(id, send, cancelled?)`: yield.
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
  `replayCheck`, `detectYields`, `validateEveryWrite`, `freshReadBeforeWrite`, `debug`. An unknown
  name is refused when declared. The development checks are always on in Studio and in tests.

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

### Fixed

- Receipts: the grant of a purchase runs with yield detection. A grant that yields is stopped
  where it stands and one that raises is caught; both answer `NotProcessedYet` and record nothing.
  Before, a yielding grant could let a save take the grant without its purchase id, and a receipt
  asked again after a crash granted twice.

### Known limits

- The renewal period is a constant (10 seconds), not an option.
- Outside receipts, a yield in game code is refused but its thread is left to end by itself.
- Trades, dropped items, audit, switches, player text and the `unlocked` mode are written and
  tested on the core, and still hardening.
- No game with players has run on the library yet.
