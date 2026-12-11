# Design of the core and its modules

How the library keeps the guarantees of [`requirements.md`](requirements.md), precisely enough to
implement from. The requirement ids used here (A1, P3, T2...) are the ones of that document. The
fault-injection bench that proves each of them is described in [`bench.md`](bench.md), and the
numbers to beat are in [`bench-baseline.md`](bench-baseline.md).

Version 1 of the core, session mode, is built in `src/` from sections 3 to 10, with the plug-in
interface of 11.1. Receipts, the inbox with the dropped items, the audit and the switches (11.2,
11.3, 11.5, 11.6) are built on it in `modules/`; transactions (11.4), leaderboards and the
tools are not. Sections 18 to 26 carry version 7 of the requirements and are not built yet;
their work is listed in section 27. Section 29 carries version 8 (what games need: views, Studio
without API access, several records per player, update steps, times, unknown keys; its import,
S7, was dropped by the owner), with its work in 27.1. Where this design departs from the
requirements or adds to them, the change is listed in
[Deviations and additions](#15-deviations-and-additions), and it is a proposal for
`requirements.md`, which stays the source of truth. What the implementation changed or left out
is at the end of that list.

> **Historical.** On 2026-12-03 the markers of the core, the naming manifest and its
> `acknowledgedReset`, the `testers` override and `createBreaker` were removed or never built
> ([requirements changelog](requirements.md#changelog)). Where this design still describes them
> (sections 2, 10, 11.7, 14, 15, 31.7, 32 and 35.2), it records what was decided then, not what the
> library does.

## Contents

1. [Principles](#1-principles)
2. [Components and file layout](#2-components-and-file-layout)
3. [Injected services](#3-injected-services)
4. [The record](#4-the-record)
5. [Parameters](#5-parameters)
6. [The three writes](#6-the-three-writes)
7. [The session protocol](#7-the-session-protocol)
8. [Save outcomes](#8-save-outcomes)
9. [The developer API](#9-the-developer-api)
10. [Loading a record: schema, migrations, corruption](#10-loading-a-record-schema-migrations-corruption)
11. [Modules](#11-modules)
12. [Plugging into the bench](#12-plugging-into-the-bench)
13. [Failure analysis](#13-failure-analysis)
14. [Requirement map](#14-requirement-map)
15. [Deviations and additions](#15-deviations-and-additions)
16. [To settle on the bench and on the real service](#16-to-settle-on-the-bench-and-on-the-real-service)
17. [Model checking](#17-model-checking)
18. [Control](#18-control)
19. [Values in memory](#19-values-in-memory)
20. [Development checks](#20-development-checks)
21. [Results and errors](#21-results-and-errors)
22. [The stored form](#22-the-stored-form)
23. [The edges of a session](#23-the-edges-of-a-session)
24. [Migrations per step and across slices](#24-migrations-per-step-and-across-slices)
25. [Player text](#25-player-text-e11)
26. [Alerts and test layers](#26-alerts-and-test-layers)
27. [Work for version 7](#27-work-for-version-7)
28. [Credits](#28-credits)
29. [Version 8: what games need](#29-version-8-what-games-need)
30. [Serializer and migration lists](#30-serializer-and-migration-lists)
31. [The developer surface after three adoptions](#31-the-developer-surface-after-three-adoptions)
. [Orders and staged rollouts](#33-orders-and-staged-rollouts)
34. [The shared mode](#34-the-shared-mode)
36. [Trades across instances](#36-trades-across-instances)
37. [A purchase that acts on a world](#37-a-purchase-that-acts-on-a-world)
38. [A smaller zone `tx`](#38-a-smaller-zone-tx-proposal-of-2026-12-09)

## 1. Principles

Seven rules decide everything below.

1. **The key is the only judge.** Every decision about ownership is taken inside an `UpdateAsync`
   transform, on the value the service holds. Memory, messages and clocks only decide when to ask.
2. **Two fences, not one.** The *storage fence* (the epoch checked in every transform) stops a
   stale server from writing. The *local lease* (a duration on the server's own clock) stops a
   stale server from letting value out of memory before it has heard that it is stale. The baseline
   has the first and not the second, which is where its P2 breaches come from.
3. **Liveness is a counter, never a date.** A taker proves a holder dead by watching a counter stay
   still for a duration measured on the taker's own clock. No date written by one server is ever
   compared with the clock of another.
4. **A write is a complete state, built before it is sent.** A retry or a late duplicate can then
   only write the same thing or be refused, never apply twice.
5. **Value leaves through a door the library holds.** A named operation that lowers a declared
   total, or anything that touches another key, goes through one check (`canMoveValue`) computed at
   the moment of the call.
6. **The core knows no module.** Receipts, inbox, transactions, audit and switches are plug-ins
   with their own zone of the record. A game without transfers loads none of them and its record
   carries none of their zones.
7. **The developer controls every trade-off, never a guarantee alone.** Safe defaults; options
   per instance and per slice for timings, sizes, serializers, the freeze and the writing mode; a
   whole mode for the guarantees; development checks always on in Studio and tests (section 18).

## 2. Components and file layout

The layout follows the owner's conventions for Roblox projects: one function per file, named after
it; types in a `*Types.luau` that returns `nil`; constants in a `*Format.luau` that returns a frozen
table; the spec next to its file as `<name>.spec.luau`; strict Luau (set by `.luaurc`) with no
unexplained cast; every file under 300 lines. Requires are relative strings, as in `bench/`,
because the library must load in Lune and under any mount point a game chooses.

Dependencies go one way: `libraries` knows nothing; `core` requires `libraries`; `modules` require
`core` and `libraries`; `testing` requires all three. No file of `core` requires a module.

```
src/
  init.luau                         the public table, re-exports only
  KuraTypes.luau              public types (Slice, Operation, Result, Pending, SaveOutcome...)
                                    and the plug-in interface (Plugin, Host, SaveContext, Moved)

  libraries/                        knows no player data
    createSignal.luau               connect(listener) -> cleanup, fire
    createTokenBucket.luau          rate limits (E6)
    createLane.luau                 one write in flight per key, one queued, coalesced
    nextBackoff.luau                exponential delay with jitter
    deepFreeze.luau                 freezes every value handed out (all environments, docs/values.md)
    isStorable.luau                 what a data store accepts (no NaN, no mixed keys, no holes;
                                    buffers unless refused)
    measureBytes.luau               size of a value: the length of the services' JSONEncode
    estimateBytes.luau              the same with no encoder, never below the encoder's length
    containsBuffer.luau             whether a value holds a buffer (none in a live value)
    isFiniteNumber.luau             not NaN and not infinite
    deepCopy.luau                   a copy that shares no table and no buffer
    LibraryFormat.luau              how JSONEncode writes a buffer in base64 or compressed, and
                                    the numbers %.17g writes shorter than the encoder
    elapsedSince.luau               the two-clock duration of section 7.3
    exhaustiveMatch.luau            ends a match on a union or a tag, typed never: every case checked
    safeCall.luau                   calls code the library does not own; the stack is taken in the
                                    handler of xpcall, where the error was raised
    safeRun.luau                    the same for a function that returns nothing

  core/
    services/
      ServiceTypes.luau             the ports of section 3
      createRobloxServices.luau     the ports over the real engine
      findRobloxEngine.luau         the engine read from the globals (the only file that names one, 3.1)
    budget/
      BudgetTypes.luau              Class, ThrottleLevel, Budget
      BudgetFormat.luau             rates, the default reserve, shares, pauses
      createBudget.luau             the allowance of an instance and its waits (23.4)
      classifyThrottle.luau         the level a throttle code names, from an error text
    naming/
      NamingTypes.luau              Context, Subject, Name
      NamingFormat.luau             prefixes, separators, length limits
      buildName.luau                (context, kind, subject) -> { store, key }
      parseName.luau                the inverse
      resolveContext.luau           context of this server: environment, Studio, overrides
      buildSessionId.luau           "<jobId>#<n>", and parseSessionId.luau
      recordName.luau               the name of a record between records, "<kind>/<key>"
      locateRecord.luau             the inverse: where a named record is stored
    record/
      RecordTypes.luau              the stored shape of section 4
      RecordFormat.luau             format number, zone names, who may write each zone
      readRecord.luau               narrows `unknown` to Record, or says why not
      createRecord.luau             the record of a key that never existed
      isSessionRecord.luau          an owner, an epoch or a request: a record of the session mode
      carryKeyInfo.luau             user ids and metadata to return from every transform
      stampWritten.luau             build and server of this write
    slices/
      SliceTypes.luau
      SliceFormat.luau              size limits
      slice.luau                    declares a slice, returns its typed handle
      inferValidator.luau           a validator from a default value
      fillFromDefault.luau          adds the fields a stored value lacks
      measureTotals.luau            runs the declared totals of a slice
      checkSlice.luau               validate, storable, size (E7)
      prepareLoad.luau              decode, migrate, fill, validate: a copy or a refusal
      runMigrations.luau
      migrationSlice.luau           the slice a listed migration belongs to
      encodeSlices.luau             live values to stored values (serializer, pending "down")
    operations/
      OperationTypes.luau
      operation.luau                declares a named operation
      runOperation.luau             pure: data, args -> new data, result, deltas
      classifyFlow.luau             does this change move value out
    session/
      SessionTypes.luau
      SessionFormat.luau            every duration of the protocol
      createSessions.luau           the sessions of this server, by key
      loadSession.luau              the load loop
      acquireTransform.luau         write 1
      acquireUnlocked.luau          removed 03/12, owner (unlocked), and saveUnlocked.luau
      refuseAcquire.luau            what write 1 saw when it refuses, for every mode
      saveTransform.luau            write 2
      saveSession.luau              snapshot, send, resolve
      sendSave.luau                 the call of write 2, the record measured, the outcome classified
      scheduleSaves.luau            per-profile deadline and retry, under the budget (E3)
      saveClass.luau                how long a periodic save can wait for the budget (23.4)
      forcedSaveRefused.luau        the limit of saveAsync (E6)
      recordRefusal.luau            the whole record against its limit, at an edit (23.5)
      watchRecordSize.luau          a large record and a large average, reported once (E7)
      releaseSession.luau           save and release in one write
      leaseConfirmed.luau           the lease check, computed at call time
      takeoverDue.luau              has the holder been still long enough
      classifyError.luau            Failed or Unknown, from an error text
      resolveUnknown.luau           Unknown to Saved or Failed, from lastSession
      closeSessions.luau            BindToClose (E4)
      restartSessions.luau          an announced restart: save at once and again near its time (E8, 23.6)
      saveHeldSessions.luau         a save of every record held, asked for at once
      teleportSession.luau          the teleport of 23.1 (E9)
      mergeSaveKinds.luau           the more urgent of two requests of a lane
      createBreaker.luau            stops loads above a failure rate (I4)
      mergeZones.luau               the zones of the plug-ins, inside write 2 (11.1)
      tellSaved.luau                afterSave of every plug-in
      resolvePlugins.luau           resolveOnLoad of every plug-in
      closePlugins.luau             beforeClose of every plug-in, bounded
      moveRefusal.luau              why value may not leave: closing, lease, a plug-in
      askHook.luau                  one hook that answers a reason: raised, ignored or a reason
    store/
      StoreTypes.luau
      createStore.luau         builds the instance: registry, sessions, plug-ins
      createSliceHandle.luau        the typed handle of a slice and its calls (9.4)
      read.luau
      update.luau
      apply.luau
      applyAll.luau
      step.luau
      observe.luau
      onChanged.luau
      onBeforeSave.luau
      bindPlayers.luau              PlayerAdded and PlayerRemoving to load and release
      applySteps.luau               the steps on one session, all or nothing, with what they moved
      applyNamed.luau               one operation by name, for a module: never raises
      askAllow.luau                 the game's allow hooks; a credit or a grant asked, answer ignored
      addAllowHook.luau             one list for store.allow and slice.allow
      originOf.luau                 the origin of a call, or the one host.within gives its thread
      createHost.luau               what a module is built on (11.1)

  modules/
    receipts/                       ReceiptTypes, ReceiptFormat, createReceipts, processReceipt,
                                    mergeReceipts (readNumbers, keepNewest: libraries/)
    inbox/                          InboxTypes, InboxFormat, createInbox, transfer, send,
                                    depositTransform, deliverOutbox, applyInbox, mergeInbox,
                                    sweepOutboxAsync
    transactions/                   TransactionTypes, TransactionFormat, createTransactions,
                                    transact, prepareParticipant, decideTransform,
                                    resolveTransaction, acknowledgeTransform, mergeTransaction,
                                    sweepTransactionsAsync
    audit/                          AuditTypes, AuditFormat, createAudit, buildEvent,
                                    createAnalyticsSink, mapEconomyEvents
    switches/                       SwitchTypes, SwitchFormat, createSwitches, readSwitches
    serializers/                         SerializerTypes, serializers, bytesSerializer, recordSerializer, withPath, arrayLength,
                                    arraySerializer, mapSerializer; compact/: compactSerializer, plainSerializer,
                                    packValue, unpackValue (docs/values.md)
    leaderboards/                   createLeaderboards (derived data, after version 1 of the core)

  testing/                          ships to games (A8), an entry of its own (init.luau) that the
                                    main entry never loads
    createMemoryServices.luau       synchronous ports with a manual clock
    createMemoryDataStore.luau      the port of bench/fakes, without latency
    failNext.luau                   failNext(op, key, "before" | "after")

bench/adapters/createKuraAdapter.luau     the third adapter (section 12), with createCoreSend
                                                (transfers), readCoreStored, readCoreTransit
                                                and readCoreWorld
bench/completion/                                 completion and type errors under both solvers (9.4)
tools/                              Lune tools over Open Cloud: read, decode, hold, order,
                                    restore, erase, sweep (X2, X4, X5); built: orders/
                                    (placeCloudOrderAsync, refundCloudOrderAsync: 33.1)
```

Every file above has its spec next to it. A spec of `core` runs on `testing/createMemoryServices`;
the protocol as a whole is proved by the bench, not by specs.

## 3. Injected services

The core receives every service as a port, the option `services` of `createStore(options)`,
so the same code runs in Roblox, in Lune specs and in the bench (A8). On Roblox the game hands over
none, and the ports are built over the engine one file finds (3.1). The data store
port is exactly `DataStore` of [`bench/fakes/DataStoreTypes.luau`](../bench/fakes/DataStoreTypes.luau),
which mirrors `GlobalDataStore`.

```luau
export type Services = {
    -- DataStoreService. `getFresh` is GetAsync with UseCache = false: the value the service
    -- holds now, not the one this server cached (6.5).
    dataStores: {
        get: (name: string) -> DataStoreTypes.DataStore,
        getFresh: (name: string, key: string) -> (unknown, DataStoreTypes.KeyInfo?),
    },
    clocks: {
        clock: () -> number, -- os.clock: local durations only
        time: () -> number, -- os.time: second local measure of a duration, and display
    },
    tasks: {
        spawn: (fn: () -> ()) -> (),
        delay: (seconds: number, fn: () -> ()) -> () -> (), -- returns its cancel
        wait: (seconds: number) -> number,
        -- task.spawn(thread, arrived): how every wait of the library is woken (23.3)
        resume: (waiter: thread, arrived: boolean) -> (),
    },
    server: {
        jobId: string, -- made up in Studio, where JobId is empty
        placeId: number,
        build: string, -- place version, or what the game gives
        isStudio: boolean,
        bindToClose: (callback: () -> ()) -> (),
        -- game.ServerRestartScheduled (E8): the earliest time of the restart, in Unix seconds.
        restartScheduled: ((announced: (restartAt: number) -> ()) -> ())?,
    },
    random: { next: () -> number }, -- jitter only; seeded in the bench
    report: {
        warn: (message: string) -> (),
        count: (name: string, amount: number) -> (), -- counters for X3
    },
    -- Only bindPlayers uses it. Nothing in the core is keyed by a Player. Its optional
    -- `teleportFailed` is TeleportService.TeleportInitFailed (E9).
    players: PlayersPort?,
    -- HttpService:JSONEncode. The size of a value is the length of its text (E7), so the size
    -- checked is the size Roblox computes; without it (a memory world) the size is estimated.
    json: { serialize: (value: unknown) -> string }?,
    -- Removed 03/12, owner: the reserved `messaging` field (P5: no message is sent).
    -- messaging: MessagingPort?,
}

export type PlayersPort = {
    -- Calls `joined` for each player present and each arrival. `left` fires once for that visit.
    observe: (joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()) -> () -> (),
    kick: (userId: number, message: string) -> (),
}
```

`MarketplaceService`, `AnalyticsService` and ordered data stores are ports of the modules that need
them, not of the core.

### 3.1 The engine found by the library

A game writes `createStore({ storeName = "mygame" })` and nothing else: no line
hands the library `game`, `task`, `Instance`, `Enum` and `warn`. With no `services` in the options,
`createStore` calls `createRobloxServices()`, which builds the ports over what
`findRobloxEngine` answers. That file is the only one of `src/` that names a Roblox global, and
`entryGraph.spec` fails on any other that reads `game`, `Instance`, `Enum`, `workspace` or
`script` (a scan of the sources with their comments and strings blanked, `findGlobalReads`).
`bindPlayers(store, messages?)` takes the services of the instance (`Kura.internal.hostOf(store).services`), and
`sweepOutboxAsync` the engine's unless given others. Injection is kept for everything else: a spec
passes a memory world's, a game that wants its own sinks passes
`createRobloxServices({ fail = ..., log = ..., count = ... })`, a spec of the engine port passes a
fake engine in `options.engine`.

**Why a plain `if game then`.** On Roblox `game` is the DataModel; in Lune a global nobody set
reads as nil, the branch is skipped, and the call raises
``no Roblox engine here: pass `services` ``. That is the whole detection, the pattern other
libraries that run in both places use (`if game and workspace then`). Two details come from the
Roblox definitions under the old solver: `game ~= nil` is refused there (a DataModel and nil have
different metatables), so the test is the truth of `game`; and Roblox declares `warn` generic,
`<T...>(T...) -> ()`, which that solver does not narrow to `(message: string) -> ()`, so the
engine carries a function that calls it.

**Why a definitions file.** The repository analyses on the standard platform with the Lune
definitions, where these globals do not exist. `.lune/definitions/robloxGlobals.d.luau` declares
the five `findRobloxEngine` reads, and only those, `unknown` except `warn`: any other use of them
in the repository is still an error of the analysis. `lune run analyze` and `lune run completion`
pass it to luau-lsp under both solvers. A game analysing with the Roblox definitions never loads
it and analyses the library clean under both solvers (checked on 2026-12-02 with a current
Roblox definitions file); a game analysing the library on the standard platform adds
it ([Studio and testing](guides/studio-and-testing.md)).

**What was refused.** `getfenv`, `_G`, `rawget` on an environment, `--!nocheck` and a cast to
`any` to hide a global: each hides the read from the analysis or depends on how an environment is
built, where a plain global read is checked by both solvers and behaves the same in every runtime.
A compatibility overload of the old positional `createStore(services, config)` was not kept:
no game with players runs on the library yet.

## 4. The record

One key per player holds everything (S1). The same shape serves any other kind of record (a world
key, T4); only the naming differs.

### 4.1 Type

```luau
-- core/record/RecordTypes.luau
export type Owner = {
    -- Absent when nobody holds the record. An absent lock is nobody's, never "still ours".
    sessionId: string?,
    -- Goes up by one at every acquisition, never down, and stays when the record is released.
    epoch: number,
    -- Goes up by one at every write of the owner. The sign of life a taker watches.
    renewCount: number,
    -- The lease of the owner, in seconds (the option `renewSeconds` times three): a taker waits at
    -- least this plus its margin (7.5). Absent in a record of an earlier version, and once released.
    lease: number?,
}

-- The last write of an owner, so an owner can recognise its own write after an error (E1).
export type LastSession = { session: string, revision: number }

-- Third-party zone: asks the holder to save and release. It names the session it targets,
-- so a late request never ends a later session.
export type ReleaseRequest = { target: string, targetEpoch: number, by: string }

export type Written = { build: string, server: string, place: number, at: number }

export type Meta = {
    owner: Owner,
    lastSession: LastSession?,
    release: ReleaseRequest?, -- third-party zone (core)
    migrations: { string }, -- "<slice key>/<migration name>", in the order applied
    written: Written, -- stamped by every write, whoever makes it (I5)
    erased: number?, -- stronger than the lock (X5)

    -- Zones of modules, absent when the module is off:
    receipts: { [string]: number }?, -- owner zone: purchase id -> order of arrival
    sent: { [string]: number }?, -- owner zone: target record -> last sequence number used
    applied: { [string]: number }?, -- owner zone: source record -> last sequence number applied
    outbox: { [string]: Delivery }?, -- owner zone: debited, not yet acknowledged
    parked: { [string]: Delivery }?, -- owner zone: received, could not be applied
    inbox: { [string]: Delivery }?, -- third-party zone
    tx: PreparedTransaction?, -- transaction zone: at most one
    resolved: { [string]: ResolvedTransaction }?, -- owner zone: transaction id -> its outcome here
    orders: { [string]: SupportOrder }?, -- third-party zone

    -- Zones written by a build this server does not know are carried through unchanged.
    [string]: unknown,
}

export type Record = {
    format: number, -- RecordFormat.FORMAT, 1
    -- Every slice by its key. A slice this build does not declare is kept as it is (A2, S1).
    data: { [string]: unknown },
    meta: Meta,
}

export type Delivery = {
    from: string, -- source record, "<kind>/<key>"
    to: string,
    seq: number, -- per pair of source and target
    operation: string, -- name of the credit operation
    args: unknown,
    amounts: { [string]: number }, -- total name -> amount, measured at the debit
}

export type PreparedTransaction = {
    id: string,
    participants: { string },
    future: { [string]: unknown }, -- slice key -> value if committed
    at: number,
}

-- What this record did with a transaction, kept so a late prepare is refused and so the
-- coordinator reports what the key holds. `order` counts up; the oldest are dropped.
export type ResolvedTransaction = { outcome: "applied" | "aborted", order: number }

-- The stored form and its owner zones (`ordersDone`, `ordersRefused`, `hold`) are in 33.1.
export type SupportOrder = { kind: "apply" | "hold" | "lift", operation: string?, args: unknown? }

return nil
```

**The lease date is not a field.** The only date the protocol reads is `KeyInfo.UpdatedTime`, which
the service stamps with its own clock. A server never writes its own `os.time` into anything the
protocol decides on (`written.at` and `erased` are for people and tools).

`KeyInfo.Version` changes at every write on the real service, while `ListVersionsAsync` keeps one
version per UTC hour. The protocol decides on neither: what it compares is in the value (epoch,
`renewCount`, revision), so it reads the same in the fake, in a tool and after a restore.

**Key info.** Every transform returns `value, userIds, metadata`, with the user ids and the
metadata it was given (`carryKeyInfo`), because a transform that returns the value alone clears both
(observed by qvyra in Geode, and confirmed by our first run on the real service). The first write of a player record sets
`userIds = { userId }`.

### 4.2 Who writes what

| Zone | Written by | Rule |
|---|---|---|
| `data`, `meta.owner`, `lastSession`, `migrations`, `receipts`, `sent`, `applied`, `outbox`, `parked`, `resolved` | the owner only | through write 2, cancelled when the epoch changed |
| `meta.owner` at acquisition | a taker | through write 1 only |
| `meta.release` | any server | sets a request; never touches another field |
| `meta.inbox` | any server, tools | adds an entry; never removes one |
| `meta.orders` | any server, tools | adds an order; never removes one (33.1) |
| `meta.tx` | the coordinator, which in version 1 is the owner | see 11.4 |
| `meta.erased` | the erasure tool | ignores the lock |
| `meta.written` | every write | |

The owner's save never takes a third-party zone from memory: it starts from the stored value of
the zone and lets the zone's plug-in merge it. Entries leave a third-party zone only in an owner's
write that also carries their effect.

### 4.3 Example

A player with coins, an inventory, one gift sent and not yet acknowledged, one gift received and
not yet applied, held by a server.

```luau
{
    format = 1,
    data = {
        coins = { balance = 1250 },
        inventory = { items = { ["sword-00f3"] = { kind = "sword", madeBy = "Forge.craft" } } },
        seasonPass = { tier = 3 }, -- declared by another place of the universe: kept as it is
    },
    meta = {
        owner = { sessionId = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20#12", epoch = 41, renewCount = 7, lease = 30 },
        lastSession = { session = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20#12", revision = 7 },
        migrations = { "coins/balance-table" },
        written = {
            build = "318",
            server = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20",
            place = 1234567890,
            at = 1796054400,
        },
        receipts = { ["1234567890_receipt_a1"] = 1 },
        sent = { ["player/u2345678901"] = 3 },
        applied = { ["player/u3456789012"] = 1 },
        outbox = {
            ["player/u2345678901#3"] = {
                from = "player/u1234567890",
                to = "player/u2345678901",
                seq = 3,
                operation = "Coins.receiveGift",
                args = { amount = 50 },
                amounts = { coins = 50 },
            },
        },
        inbox = {
            ["player/u3456789012#2"] = {
                from = "player/u3456789012",
                to = "player/u1234567890",
                seq = 2,
                operation = "Coins.receiveGift",
                args = { amount = 10 },
                amounts = { coins = 10 },
            },
        },
    },
}
```

A released record has `owner = { epoch = 41, renewCount = 9 }` with no `sessionId`. Every table is
a dictionary with string keys or a plain array, so it stores as it is (S4: no dense encoding).

## 5. Parameters

Every duration and limit is a named constant in a `*Format.luau`. None is final: the bench fixes
them before version 1 (requirements, section 8). The values below are where the sweeps start.

### 5.1 `SessionFormat`

| Name | Start | Why this value |
|---|---|---|
| `RENEW_PERIOD_MIN_SECONDS`, `RENEW_PERIOD_MAX_SECONDS` | 10, 60 | The range of the option `renewSeconds` (18.1), which the bench proved (docs/bench.md, "The renewal period"). A lease is at most 180 s (`LEASE_MAX_SECONDS`), a load gives up at most 240 s after it began waiting (`LOAD_TIMEOUT_MAX_SECONDS`). Every duration below that follows from the period is that of the default, 10 s; an instance uses those of its own period, `sessionTimes`: the lease three periods, the stretch two, the restart lead one, the load timeout the lease plus 60 s. |
| `LEASE_SECONDS` | 30 | Long enough to survive two failed renewals. Short enough that taking a dead holder's record (35 s) beats the baseline's 46.7 s. | The lease is written in the record (`owner.lease`, 4.1), and a taker waits the longer of its own and that one, up to `LEASE_MAX_SECONDS` (90): servers of two periods, during an update, never take from each other early (`renewalPeriodMixed`). |
| `RENEW_PERIOD_SECONDS` | 10 | The renewal is the periodic save (E3), so this is also the most a crash loses (baseline: 270 s, or 62 s with a 60 s auto-save) and the longest a holder takes to see a release request. 6 commits a minute per player. Measured on the real service: a commit draws one `UpdateAsync` and one write and no read, a cancelled call draws nothing, and a server with no player starts with 120 of each type. |
| `RENEW_JITTER` | 0.2 | Spreads the renewals of players who joined together. |
| `RENEW_STRETCH_SECONDS` | 20 | While the request budget is low, a periodic save waits for it at most until this long after the last one (23.4): one retry fits before the exits close at 25 s, and a taker still sees a live holder. |
| `RENEW_BUDGET_SHARE` | 0.35 | The most the renewals may take of the 20 writes a minute a player brings to the budget of the experience (E10). With the jitter a period lasts 9 s on average: 6.7 renewals a minute, a third of 20. Measured on the bench for a full server (23.2). |
| `MOVE_MARGIN_SECONDS` | 5 | The holder stops letting value out 5 s before its lease ends. Covers clock rate differences (1 percent of 30 s is 0.3 s), a frame, and slack. |
| `TAKEOVER_MARGIN_SECONDS` | 5 | The taker waits the whole lease plus this. With the move margin, a holder stops at 25 s and a taker takes at 35 s: 10 s between them. |
| `SERVICE_CLOCK_TOLERANCE_SECONDS` | 2 | Taken off the age credit of 7.5, for stamps of the service that would disagree. |
| `SAVE_RETRY_SECONDS` | 1, 2, 4, 8, then the period | A failed save is tried again at once, not at the next period (the baseline waits a full period: 731 s lost in `repeatedSaveFailures`). Each with 25 percent jitter (P5). |
| `CALL_TIMEOUT_SECONDS` | 20 | A call with no answer after this counts as `Unknown` and the lane moves on. |
| `LOAD_POLL_SECONDS` | 0.5, 1, 1, 2, 2, then 4 | A released record is seen within a second; a wait of 35 s costs about 12 fresh reads, which draw on the read budget the saves leave untouched. |
| `CACHE_WINDOW_SECONDS` | 5 | How long a value this server read may be served again to `GetAsync` and to a transform (6.5). About 4 s observed by qvyra; our run saw a stale value 2 s after a read. One second of margin. |
| `FRESH_READ_BEFORE_WRITE` | false | A fresh read before every write that may commit. Off since run 2 on the real service showed a commit from a cached read to be refused and rerun (Q8, atomic in 3 of 3 rounds); kept as a named option (6.5). |
| `LOAD_TIMEOUT_SECONDS` | 90 | More than the 30 s of `BindToClose` plus a takeover (35 s) plus retries (P4). A load that waits for a holder with a longer stored lease waits that lease plus 60 s. |
| `REJOIN_WAIT_SECONDS` | 30 | How long a load waits for this server's own release in flight. |
| `RESTART_SAVE_LEAD_SECONDS` | 10 | How long before the time of an announced restart every record is saved a second time (E8, 23.6): one renewal period, so the save lands before that time on a slow data store and with a wall clock that disagrees with the platform's. Nothing is released then. Not measured on the platform. |
| `RELEASE_GIVE_UP_SECONDS` | 25 | A release that cannot land is abandoned; the lease then ends by itself. |
| `RELEASE_LAST_TRY_SECONDS` | 3 | A release whose back-off would carry its next try past `RELEASE_GIVE_UP_SECONDS` waits less, so a last try goes this long before the end (a data store that answers in up to 3 s): the back-off (1, 2, 4, 8 s, then a period) otherwise left up to a period of the 25 s unused, and a throttle that ended in it cost what the release carried (bench, seed 27 of `matchEnd`). |
| `CLOSE_BUDGET_SECONDS` | 25 | Of the 30 s of `BindToClose`. |
| `RELEASE_WRITE_SECONDS` | 10 | What a release keeps for its write when it waits for a reserved slice; the wait is also bounded by one renewal period (7.2). |
| `CLOSE_POLL_SECONDS` | 0.1 | Between two looks of the shutdown at the sessions it waits for (23.3): the most the close of a server is late on its last release. |
| `IMMEDIATE_WRITES_PER_MINUTE` | 6, burst 3 | Per player, for the gestures that write at once (E6). |
| `BREAKER_WINDOW_SECONDS`, `BREAKER_MIN_LOADS`, `BREAKER_RATE`, `BREAKER_COOLDOWN_SECONDS` | 60, 20, 0.3, 300 | I4: above this rate of refused loads, the code is what is wrong. |

### 5.2 Other formats

| Format | Name | Start | Why |
|---|---|---|---|
| `SliceFormat` | `SLICE_MAX_BYTES` | 262144 | Default per slice (E7); a slice can declare its own. |
| | `RECORD_WARN_BYTES`, `RECORD_MAX_BYTES` | 1048576, 3145728 | Of the 4 MB of a key; a transaction doubles the slices it touches. The documented limit of 4 MB a minute per key was not reached by three writes of 1.6 MB in our run, so nothing here relies on it. |
| | `CHANGED_WARN_PER_SECOND` | 10 | A5: warning in Studio. |
| `ReceiptFormat` | `RECEIPTS_KEPT` | 500 | Purchase ids remembered per player. |
| `InboxFormat` | `INBOX_MAX_ENTRIES`, `INBOX_MAX_PER_SENDER` | 100, 10 | T3 quotas. |
| | `OUTBOX_MAX_ENTRIES` | 20 | A sender with this many undelivered transfers is refused at once. |
| | `DELIVERY_RETRY_SECONDS` | 2 to 60, doubling | |
| `TransactionFormat` | `TX_MAX_PARTICIPANTS` | 4 | |
| | `TX_OUTCOMES_KEPT` | 20 | Outcomes of resolved transactions a record remembers (11.4). Far more than can be in doubt at once, since a record has one transaction at a time. A game sets 1 to 100 (`outcomesKept`, checked at `create` with the other limits of the module): at 0 the write that records an outcome would drop it, and the record would stay `Busy`. |
| | `TX_ABORT_SECONDS` | 15 | An undecided transaction this old is aborted by its coordinator (T6). |
| | `TX_SWEEP_SECONDS` | 86400 | Age at which the sweeper looks at a marker. |
| `SwitchFormat` | `SWITCH_POLL_SECONDS` | 30 | The delay before a switch takes effect is at most this plus a round trip (X1). |
| | `SWITCH_STALE_SECONDS` | 120 | Without a successful read for this long, every switch is closed. |
| `RecordFormat` | `PREMIGRATION_KEEP_DAYS` | 14 | S3. |

The "maximum accepted loss" of the requirements is `RENEW_PERIOD_SECONDS` plus one call: what a
crash can take.

## 6. The three writes

The core makes three kinds of write, each one `UpdateAsync` with a pure transform that never
yields. `SetAsync` is never used on a record. A transform records what it saw in a variable of the
call, so the caller knows why it cancelled; when the service runs the transform again after a
conflict, the last run is the one that counts.

A transform is a pure function of the value it is given and of the call's input, and nothing in
it assumes that value is the latest: the service may hand it a cached one (6.5). Every condition
is evaluated again at every run.

A transform is wrapped so that an error inside it becomes a cancel with a reason, because a
transform that throws cancels silently and is not run again (a fact measured by XopoIII for
KeepBlox).

Every transform of the library on a record, these three and the tools', starts with the fold of
the time away (`foldClock`, [29.5](#295-times-on-the-services-clock-a20), [33.3](#333-times-on-the-services-clock-what-is-built-and-the-choices-it-made)):
the stamp of the last owner write enters `meta.clock` at the next write, whoever makes it.

### 6.1 Write 1, `acquireTransform`: take, ask, or take over

Input: the session id of this load (made before the first call and kept for every retry), the
holder observed so far `{ sessionId, epoch, renewCount }`, `due`, whether the taker has waited
long enough (7.5), computed before the call, and `basis`, the epoch of the fresh read the call was
decided on (0 for an absent key).

| Stored value | The transform returns | Outcome |
|---|---|---|
| absent, and absent at the read (`basis` 0) | a new record, owner `{ sessionId = mine, epoch = 1, renewCount = 0 }` | `Acquired` |
| not a record of a known format | nil | `Refused: Corrupt` |
| `meta.erased` set | nil | `Refused: Erased` |
| lists a migration this build does not know | nil | `Refused: NewerData` (S3: before the lock) |
| `prepareLoad` fails on its data (section 10) | nil | `Refused: Corrupt` or `MigrationFailed` (E5, I4, S2) |
| owner is this session | nil | `Acquired`, **adopted**: an earlier attempt landed and raised. The session starts with no lease (7.3) |
| no owner, epoch `basis` | owner `{ mine, epoch + 1, 0 }`, `release` cleared | `Acquired` |
| another owner, equal to the one observed, epoch `basis`, and `due` | the same | `Acquired` (takeover) |
| no owner in another epoch than `basis`, or absent while `basis` is not 0 | nil | `Waiting`, no holder: the next turn reads again |
| another owner, no request that targets it | the record with `release = { target, targetEpoch, by = mine }` | `Waiting`, holder observed |
| another owner, request already there | nil | `Waiting`, holder observed |

The record is taken only in the epoch of the read. A call that raised, or that `callWithin` gave
up on, may still land long after, when its load has moved on: taken by its own retry, played and
released, or taken by another server. The epoch never goes down, so a key in another epoch is a
key that moved since the read, and the copy takes nothing. Without the rule it took the released
record for a session that had already ended: a lock nobody serves, which the next load waits out
as a takeover (story `lateAcquire`, TLA+ variant `Session_LateClaimTakes`). `lastSession` would
not cover it: it names only the last session that wrote, and a session taken over before its first
save never appears there. The epoch needs no stored field.

Write 1 changes `meta.owner`, `meta.release` and `meta.written` only. It never writes `data`: the
prepared data lives in memory and reaches the key with the first save. So a load can never put a
template over existing data (E5).

### 6.2 Write 2, `saveTransform`: save, renew, release

Input: a snapshot taken when the call is made: session id, epoch, `revision` (one more than the
last one sent), the encoded slices, the owner zones as memory has them, and whether this save
releases.

| Stored value | The transform returns | Outcome |
|---|---|---|
| absent, or not a record | nil | `NotOwned` |
| `meta.erased` set | nil | `NotOwned` |
| owner absent, `lastSession` is `{ mine, revision }` of a release I sent | nil | `Saved` (my release landed, 8.2) |
| owner absent, or another session, or another epoch | nil | `NotOwned` |
| owner is mine, `lastSession.revision >= revision` | nil | `Saved` (this very write landed already, or a later one did) |
| owner is mine, `lastSession.revision` lower than the last revision this session saw `Saved`, on a fresh read | nil | `NotOwned`, counted as `write.lost`: a confirmed write is gone from the key (6.5) |
| owner is mine | the new record, below | `Saved` |

The new record:

- `data`: the stored `data`, with each slice this build declares replaced by the snapshot's value.
  Unknown slices stay.
- `meta.owner.renewCount + 1`; `meta.lastSession = { mine, revision }`; `meta.written` stamped.
- each plug-in zone: `plugin.merge(stored zone, memory zone)` (11.1).
- if the snapshot releases: `owner.sessionId` removed, `release` removed. Saving and releasing
  are one write (P4).
- if the stored `meta.release` targets this session and epoch and the snapshot does not release:
  the write is an ordinary save, the request stays in the key, and the transform **reports** it.
  The holder then stops value moving and sends the save that releases (7.2). A request that targets
  another session is removed and ignored.

**Why the transform does not release by itself.** An earlier draft removed the owner inside any
write 2 that read a request. The holder only learns of it from the reply: between the landing and
the reply the record has no owner, another server can acquire it at once, and the former holder
still passes `canMoveValue`, with a recent lease and a last outcome `Saved`. TLC shows it in ten
states (`broken/Session_ReleaseInRenewal`). Two fixes pass the model:

- *the one taken*: report, stop value moving, then release. One more call, only on a handover from a
  holder that had not noticed the departure. The data is read-only before the releasing snapshot
  is taken, so no edit is lost in the round trip either;
- *the alternative* (`Session_altfix.cfg`): keep the release inside the renewal and refuse value
  moves of value while any write 2 of the session is in flight or its reply unhandled. It saves
  the call, but stops value moving during every save of every session, for as long as the service
  takes to answer: a shop that flickers every ten seconds, and a slow data store that stops value
  moving for everybody. The rare extra call is the cheaper price.

The condition "owner is mine" is `sessionId == mine and epoch == mine`. An absent lock fails it:
after a takeover and a release by the taker, the former holder finds no lock and writes nothing
(the flaw seen in Nevermore's DataStore, scenario `stolenReleasedThenOldWrites`).

The revision check is the stamp of KeepBlox (XopoIII): a duplicate of an old save that the service
runs late can never put older data back.

### 6.3 Write 3: a third-party zone

`requestRelease` is part of write 1. The others belong to modules (`depositTransform`, the support
order, the erasure). Each reads the record, changes its own zone and `meta.written`, returns the
key info it was given, and cancels on anything unexpected. None changes `renewCount`, so a
third-party write never looks like a sign of life from the holder.

The support order is `orderTransform` (33.1): it adds one order to `meta.orders`, keyed by an id
the caller chooses, and refuses an id already there or among the ids the owner counted done, a
full zone (100 orders, 10 of one sender) and a record erased or not readable. It never touches
`data`, the owner, `renewCount` or the epoch, and needs no session: any server calls it, and a tool
over Open Cloud runs the same transform. A cancel is believed only on a fresh read (6.5), the rule
of the deposit. The owner's merge drops an order from the zone only in the write that carries its
effect and its id among the done.

### 6.4 One lane per key

`createLane` gives every key of this server one lane: at most one call in flight and one queued.
A queued save and a queued release coalesce into the release. Because a snapshot is taken when the
call leaves and not when it is asked for, two updates with no wait between them go out in the same
save (A1), and coalescing needs no merge. Nothing ever removes a queued release from a lane (E4).

### 6.5 The read cache: what a transform may be looking at

**What is known** (first run of the conformance suite on the real service, the measurement
`updateReadsCache` of [`bench.md`](bench.md)). A server that read a key is served that value again
for a few seconds, by `GetAsync` and by `UpdateAsync` alike: a transform was given 4 while the key
held 5. `GetAsync` with `UseCache = false` returned 5. A cancelled `UpdateAsync` draws no budget,
and qvyra measured for Geode that it answers within milliseconds: it never asked the service. So
**a transform that returns nil on its first run has only given an opinion about the cache.**

**What the commit does** (run 2 on the real service, question Q8 of [`bench.md`](bench.md), the
measurement `staleCacheCommit`: atomic in 3 of 3 rounds). A commit computed from a cached value is
refused: the transform first saw the cached value, was run again on the current one, and that
result was committed (it saw 12 then 14, 18 then 21, 25 then 28). `UpdateAsync` stays a
compare-and-set behind a stale cache. The cache can therefore mislead a transform that cancels,
and never one that commits.

**Rules that follow.**

1. **A cancel that ends something is confirmed on a fresh read.** Before a session ends on
   `NotOwned`, before a load is refused, before a deposit is counted as `AlreadyApplied`, the same
   pure function is evaluated on `getFresh`. Without this, a save sent within the window of an
   older read (a poll just before the acquisition) could see the previous owner and end a session
   that holds the record.
2. **Polls are fresh reads.** `loadSession` polls with `getFresh` and calls write 1 only when that
   read shows something to write: a free record, a missing request, or a takeover that is due. A
   poll through a cancelled `UpdateAsync` would be free but could keep showing a holder that has
   released; Geode's change of server went from 5.1 s to 0.6 s with a fresh read before the retry.
3. **What a takeover relies on comes from one value**: the holder observed and the `UpdatedTime`
   used for the age credit are taken from the same read or the same committed write.
4. **A lost write stays visible.** The value carries the epoch, `lastSession.revision` and the id
   of every third-party entry, so a writer that reads the key again can tell that something it saw
   committed is gone (the last row of 6.2). It costs nothing and is the alarm if the service ever
   behaves otherwise.

**What the cache does at each point.**

| Point | Effect of the cache | Safe because |
|---|---|---|
| write 2 | the first run may see an old value; if it returns a record, the commit is refused and the run on the current value decides | the decision that counts is made on the stored value |
| write 2 cancels on the first run | a false `NotOwned` is possible | rule 1 |
| write 1, takeover | the first run may see the holder as observed although it renewed; the commit is refused, the rerun sees the new `renewCount` and cancels | the takeover is still conditional on the stored owner |
| the wait before a takeover | a stale observation shows an older `renewCount`; the takeover then fails on the current one and the observation starts again | the wait can only get **longer**, never shorter. The holder's last renewal is never later than the instant the taker saw the value, cached or not |
| age credit | `U1` and the holder observed come from the same value (rule 3). If that value was stale, the holder renewed since and the takeover fails on `renewCount`. If the takeover commits, no renewal followed that value, so `U1` is not earlier than the holder's last write | the credit is never larger than the time really passed |
| third-party writes | a deposit computed on a stale record is refused and rerun on the current one | no entry and no owner write is lost |

**`FRESH_READ_BEFORE_WRITE`, off by default.** A named option that puts a `getFresh` before every
write that may commit, at the price of one read per write. Run 2 made it unnecessary; it stays as
the switch to pull if a later measure contradicts run 2.

**If a later measure contradicts run 2.** Three rounds are a measurement, not a proof, and the
service can change. A commit that replaced a newer value would show as `write.lost` (rule 4) and
as a `stale` round of `staleCacheCommit`, which the conformance suite keeps running. The answer
would then be, in order: turn `FRESH_READ_BEFORE_WRITE` on and add `CACHE_WINDOW_SECONDS` to the
takeover wait; if a fresh read does not decide what the transform is given, send no committing
write to a key within `CACHE_WINDOW_SECONDS` of this server's last read of it; and if a commit
were unchecked even then, no client rule could make a conditional write safe, P1 would become
"detected within one renewal period", and section 10 of the requirements would have to say so.

## 7. The session protocol

A session is this server's hold on one record, from an acquisition to a release or a loss. Sessions
are kept by key in `createSessions`. Nothing is keyed by a `Player` (P4).

### 7.1 States

```mermaid
stateDiagram-v2
    [*] --> Loading: load
    Loading --> Loading: Waiting (poll)
    Loading --> Held: Acquired, plug-ins resolved
    Loading --> [*]: Refused, timeout, cancelled
    Held --> Releasing: release, close, request seen
    Held --> [*]: NotOwned (sessionLost)
    Releasing --> [*]: Saved (released)
    Releasing --> [*]: NotOwned, or gave up
```

`Held` has two faces, value can move or cannot, and the difference is **not a stored state**: it
is the value of `canMoveValue`, computed from the clock at every call (7.3). No timer moves a
session from one to the other, so a server that wakes from a pause cannot move value, in whatever
order its threads resume. It is a state of ownership, not a permission.

| State | Reads and updates | Moves of value | Writes it makes |
|---|---|---|---|
| `Loading` | none (`read` gives nil) | none | write 1, by polls |
| `Held`, value can move | yes | yes | write 2 every period and on demand |
| `Held`, value cannot move | yes: the player keeps playing | refused, `NotConfirmed` | write 2, retried with back-off |
| `Releasing` | reads only | refused | write 2 with release |
| ended | none | none | none |

A teleport (23.1) adds two states between `Held` and the end, both read-only with value unable
closed, as `Releasing` is: `Teleporting`, while its one write that saves and releases is asked for
or in flight, and `Resolving`, once that write answered `Unknown` and until an ordinary save
tells whether the release landed. From either the session goes back to `Held`, ends, or is
released by the game or the shutdown like a held one.

### 7.2 Events and transitions

| From | Event | Write | To | Announced |
|---|---|---|---|---|
| none | `load(id)` | write 1 | `Loading` | |
| none | `load(id)` while this server releases the same key | none: waits for that release, up to `REJOIN_WAIT_SECONDS`, then write 1 | `Loading` | |
| none | `load(id)` while this server holds the same key (old visit not ended) | releases the old session first, then as above | `Loading` | old: `released` |
| `Loading` | write 1 says `Acquired` | | `Held` after `resolveOnLoad` of each plug-in | `loaded` |
| `Loading` | `Waiting` | write 1 again after the next `LOAD_POLL_SECONDS` | `Loading` | |
| `Loading` | `Refused`, or `LOAD_TIMEOUT_SECONDS`, or the caller cancelled | none (a session acquired meanwhile is released) | none | load result `{ ok = false, reason }` |
| `Loading` | call failed | write 1 again, with back-off | `Loading` | |
| `Held` | period elapsed, `saveAsync`, a plug-in asks | write 2 | `Held` | `beforeSave`, `saved` |
| `Held` | write 2 says `Saved` | | `Held`, lease restarted | `saved(Saved)` |
| `Held` | write 2 says `Failed` or `Unknown` | retried per `SAVE_RETRY_SECONDS` | `Held`, value cannot move until a `Saved` | `saved`, `canMoveValueChanged(false)` |
| `Held` | write 2 says `NotOwned` | none, ever again | ended | `sessionLost` |
| `Held` | write 2 reports a request for this session | value stops moving at once, then write 2 with release | `Releasing` | `canMoveValueChanged(false)`; `released("Requested")` when it is `Saved` |
| `Held`, adopted (6.1) | `Acquired` on a retry | write 2 at once | `Held`, no lease until that write is `Saved` | `loaded` |
| `Held` | `release`, shutdown | write 2 with release | `Releasing` | |
| `Releasing` | `Saved` | | ended | `released("Saved")` |
| `Releasing` | `Failed` or `Unknown` | write 2 with release again, until `RELEASE_GIVE_UP_SECONDS`, the last try `RELEASE_LAST_TRY_SECONDS` before it | `Releasing`, then ended | `released("Unknown")` if it gave up |
| `Releasing` | `NotOwned` | | ended | `released("NotOwned")` |

Each load makes a new session with a new id, `"<jobId>#<n>"` with `n` counting the loads of this
server, every instance together: the count lives on the write window the instances of a server
share (`services.writes`, 23.4), never in one instance. Two instances of one store name on one
server (two feature scripts that each call `createStore`) would otherwise both name their first
load `"<jobId>#1"`, and the second would adopt the lease of the first as its own: two holders of
one record, each told its saves landed while the other's revision check dropped them
(`createSession.spec.luau`). With distinct ids they meet as two servers do: the second asks for a
release and waits. A release takes the session, not the key, so the handler of an old visit can
never release the session of a new one (scenario `rejoinOldPlayerReferenced`).

**A release and the collectors.** The save that releases is the last call of the `beforeSave`
collectors, and a slice a plug-in reserves is not collected (11.1). So the first write of a
release waits while a reserved slice has collectors (`awaitCollectable`). The session is
`Releasing` meanwhile: value cannot move, data read only, nothing sent, so the wait lets nothing
out and is a later release in the terms of the model. A slice still reserved when the wait runs
out is skipped and counted (`collect.reserved`); a later try of the same release collects it if it
is free by then, and calls no other collector a second time.

**How long a release waits for a decision** (2026-12-02). A reservation stands for a transaction
in flight (11.4), and ends when its decision reaches memory; a release that goes before that
writes the record still prepared, which T2 forbids of a release written after its own server
decided. The wait is as long as two bounds allow, and no constant:

- *The lease*: at most one renewal period (`times.reservedWait`, the option `renewSeconds`). The
  session was renewed at most a period ago; after a period of waiting it still has its write time
  (below) before a taker may take the record, which waits the lease and its margin:
  `renew + reservedWait + RELEASE_WRITE_SECONDS <= lease + TAKEOVER_MARGIN_SECONDS` at every
  period of the range (spec `SessionFormat.spec`).
- *The budget*: the wait stops while the release still has `RELEASE_WRITE_SECONDS` (10 s) of what
  it may take, `RELEASE_GIVE_UP_SECONDS` (25 s) from its start, or what a shutdown has left of its
  `CLOSE_BUDGET_SECONDS` (25 s). Ten seconds are two tries of the write and the back-off between
  them on a data store that answers in up to 3 s, and a margin.

So a release waits up to 10 s at the default period, and up to 15 s at 20 s or 30 s; in a
shutdown, a release that starts after the plug-ins (5 s) still waits up to 10 s. The constant of
5 s it replaced was the time a shutdown gives the plug-ins, which says nothing of how long a
decision takes. On a slow data store (every call 1 to 3 s, `restartAnnouncedSlowStore`) a trade
prepared one second before a shutdown has its second prepare and its abort still on the way:
seed 5 at 20 s had the abort in memory 5.5 s after the release began, seed 9 at 30 s 4.7 s after
plus the answer of the call, and both releases wrote the record still prepared. Nothing was lost,
since the next owner read the abort from the decision key, but T2 was broken. A teleport waits
the same way (23.1).

### 7.3 The local lease (P2)

```luau
-- core/session/leaseConfirmed.luau, the whole rule
local function leaseConfirmed(session: Session, clocks: Clocks): boolean
    return session.state == "Held"
        and session.lastOutcome == "Saved"
        and elapsedSince(session.leaseStart, clocks) < SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS
end
```

- `leaseStart` is read **before** the call is sent, and kept only if that call answers `Saved`,
  or `Acquired` by a write this very call committed. The write reached the service after that
  instant, so the lease the server grants itself always ends before the one a taker has to wait
  for.
- **An adopted acquisition has no lease.** When write 1 answers `Acquired` because an earlier
  attempt had landed and raised (6.1), the record was taken before the time read for the retry. A
  taker that observed the new holder right after the first attempt counts from there, and could
  take over while a lease counted from the retry is still open
  (`broken/Session_AdoptWithLease`, sixteen states). So the adopted session is `Held` with value
  unable to move, sends a write 2 at once, and its lease starts with that write's `Saved`. Starting the
  lease at the time read before the first attempt made with this session id is probably
  equivalent, and is not model-checked; the checked rule is the one to implement.
- The check is made **at the call**, on the clock, by the code that is about to let value out. A
  check scheduled once a second, as in KeepBlox, leaves a second in which a woken server acts on
  stale data; with ProfileStore that window lasted up to 2.5 s in `frozenServer` and leaked value
  in 24 seeds of 40.
- `lastOutcome` must be `Saved`. After a `Failed` or an `Unknown`, value cannot move until a save
  lands, however fresh the lease: a save that fails may be the first sign that the record was
  taken (scenario `repeatedSaveFailures`, and "failed save followed by a transfer"). In the
  model the lease alone carries the ownership invariants, and they hold without this guard. It
  stays, because it covers value the model does not track: what the game hands over in memory
  and what a shop answers, at the one moment the server has a reason to doubt.
- `state == "Held"` excludes `Releasing`: no value leaves once a release was sent or a request
  was reported (`broken/Session_ExitWhileReleasing`).
- `elapsedSince` returns the **larger** of two local durations: the difference of `os.clock` and
  the difference of `os.time`. If one of them stopped while the server was frozen, the other still
  shows the gap. A wall clock that jumps forward only stops value moving early, which is safe. The taker
  uses the **smaller** of the two for its wait (7.5). Both are durations on one machine; no date
  crosses to another server.
- A module can block moves of value for its own reason through `moveBlocked` (a switch, a
  support hold), and keep every change away from one slice through `changeBlocked` (a pending
  transaction, 11.4).

The idea of a holder that stops by itself before its lock expires, timed with `os.clock`, is from
Suphi's DataStore Module (5uphi). The storage fence and the lease together are what Kleppmann's
article on distributed locking and Chubby describe.

**What the lease is for, given that writes are fenced anyway.** A stale server's saves are refused,
so nothing it does reaches its own record, and a transfer only leaves a record after a save that
landed (11.3). The lease covers what the library does not write: value handed over in memory by
the game, and a shop that answers a purchase. In a game with no transfers it has no visible effect.

### 7.4 Renewal

`scheduleSaves` gives each session its own deadline: `RENEW_PERIOD_SECONDS` after its last send,
with jitter. There is no rotation over the profiles, so twenty-six departures cannot delay the four
players who stay (scenario `massDepartures`). A renewal is write 2 with the current data; a profile
with nothing changed still writes, because `renewCount` is its sign of life. After a failure the
next attempt follows `SAVE_RETRY_SECONDS`.

### 7.5 Taking a record from another server (P3, P4)

The load loop, `loadSession`:

1. Make the session id. Call write 1.
2. On `Waiting`, remember the holder observed, `{ sessionId, epoch, renewCount }`, and
   `observedAt`: the clock read **after** the call or the fresh read returned. If the holder differs from the one
   remembered, in any of the three fields, start the observation again.
3. Poll with a fresh read per `LOAD_POLL_SECONDS` (6.5), and call write 1 again only when the
   read shows a free record, a missing request or a takeover that is due. A holder that is alive reads the request at its next renewal, at most `RENEW_PERIOD_SECONDS`
   later, stops value moving and sends its release; the next poll after that finds no owner and
   acquires.
4. When `takeoverDue` says the holder stayed the same for its lease plus `TAKEOVER_MARGIN_SECONDS`, the lease being the longer of the taker's own and the holder's `owner.lease` (`observedLease`),
   since `observedAt`, the next call of write 1 carries `due = true`, and the transform takes the
   record **only if the stored owner is still exactly the one observed**.
5. Give up at `LOAD_TIMEOUT_SECONDS`: the player is sent away with a message, nothing was written
   but a request (E5).

Why a live holder is never taken: a holder whose lease is open renewed less than 25 s ago by its
own clock, each renewal changes `renewCount`, and the taker needs 35 s of its own clock without a
change. The taker reads its clock after its observation and the holder before its send, so every
error of timing lengthens the taker's wait or shortens the holder's lease. A taker that freezes in
the middle only waits longer. A holder's renewal that lands after the takeover is cancelled by the
epoch, and since a lease only restarts on `Saved`, that holder's lease is not extended.

Taking over as a conditional write on what was observed, with a counter as the sign of life, is
from KeepBlox (XopoIII). The release request written in the key itself, which needs no
MessagingService, is from DataKeep (noahrepublic). A call that fails during a load is never read as "held": it is retried, and no takeover follows
from an error (a separation Nevermore's DataStore makes, by Quenty). The baseline takes at 45 s
whether the holder is
alive or not, and compares wall clocks of two servers after 630 s; both rules are gone.

**The quiet load.** `loadAsync(id, cancelled, "quiet")` is the load of a tool (the sweep of orphan
transactions, 11.4), which must never take a record from a server with players on it. It follows
the loop above with two differences. Write 1 is given `request = false`: for a holder that is not
taken over it writes nothing, so no release request ever reaches the key. And the load ends with
`Held` as soon as the holder it watches changed in any of its three fields (it renewed, or another
server took the record), or when this server itself has a session on the record. What is left is
steps 2 and 4: it watches, and takes over by the same conditional write, decided inside the
transform on the value that write replaces. A tool that reads the owner and then calls the plain
load does not get this: a holder that renews between the read and the load is asked for its
record. The quiet load takes fewer steps than the plain one and none of its own, so the session
model covers it as it is.

**Age credit from the service clock.** Without a date, a record left held by a server that crashed
would cost every later load the full 35 s, even a day later. The service's own clock gives a safe
shortcut. When the taker first observes the holder, the transform is given `UpdatedTime` of the
stored value, `U1`: the holder's last write is not later than `U1`. When the taker's request
commits, the call returns `UpdatedTime` of that write, `U2`. Both are stamps of the service, so
`U2 - U1` is time that had already passed since the holder's last sign of life when the taker
started watching. `takeoverDue` counts `max(0, (U2 - U1) / 1000 - SERVICE_CLOCK_TOLERANCE_SECONDS)`
towards the wait. A third-party write after the holder's last renewal makes `U1` later and the
credit smaller, never larger. The takeover stays conditional on the unchanged owner. The credit can
be turned off (`SERVICE_AGE_CREDIT`), and stays off until the real service is shown to stamp one
key's writes consistently (section 16). That a commit computed from a cached value is refused,
which the credit also needs, is settled (6.5).
The first run measured `UpdatedTime` 191 ms behind the server's own clock, well inside the
tolerance.

### 7.6 Quick return to the same server

`createSessions` keeps, by key, the session of this server and the promise of its release. A load
that finds a release in flight waits for it instead of asking the service who holds the record
(the answer would be "this server", and the load would wait for itself). A load that finds a
session still held (the previous `Player` object was not handled yet) releases it first. In both
cases the new load has its own session id and its own epoch.

### 7.7 Shutdown (E4)

`closeSessions` is the `BindToClose` callback:

1. Mark the server closing: loads are refused, moves of value are refused (`Closing`), plug-ins get
   `beforeClose` (a transaction in flight is decided or left for the next owner, 11.4).
2. Release every held session, all in parallel, each through its lane.
3. Wait for every release, **including those already in flight** when the shutdown began, up to
   `CLOSE_BUDGET_SECONDS`.

A periodic save that was queued becomes the release; a save in flight is followed by the release.
No path clears the closing mark or drops a queued release, so a save can never cancel a shutdown in
progress. Both rules are the lessons of Nevermore's DataStore (Quenty).

**When the budget cannot write everything** (2026-12-03). A server that holds many records with few
players (a record per region of a world) cannot release them all in 25 s: its budget is 60 + 40 x
players writes a minute, plus what is left of its start burst, and each release is one write. The
records whose release does not land keep their last save and their lock; the next server waits out
the lease. So the order matters, and two rules set it:

1. `closeSessions` starts the releases ranked by what each would lose (`closeRank`): `value` when a
   zone of a plug-in changed since the last confirmed write (a transaction resolved or asked to
   abort, a transfer sent or credited: `session.savedZones` keeps the zones that write sent, and a
   zone that is another table with the same JSON is the same), a slice that declares valuables
   changed, or a save has an unknown outcome; `progress` when another slice changed or has a
   collector; `lock` when the release only lifts the lock. By path within a rank. The first calls
   sent are the first the platform serves from the queue it keeps for each call.
2. During a shutdown a failed release tries again at the first step of the back-off (about a
   second), every time: a growing back-off spent the 25 s waiting, and the budget that came back
   meanwhile went to records that had less to lose.

Losing a `value` release breaks no guarantee: its key keeps its last save whole, a transaction left
pending is resolved at the next load from its decision key (T2), and a transfer of the inbox left
in the sender's memory is gone with its debit (T3). It undoes a move the player saw. Measured on the
transaction bench (10 seeds, `shutdownBudget100x10`): 1100 of 1100 records released and no move of
value lost, against 1055 and 12 with the order of the names and the growing back-off;
`shutdownBudget20x1`: 193 of 210 and 9, against 189 and 11. Tried and dropped: a line of turns
that let at most ten releases write at once and held lower ranks back while a record of value
waited its back-off (1020 of 1100, and 14 lost: the turns sat idle while the records of value
waited for a reserved slice). A server past its budget in play (300 records, 10 players) keeps
too few renewals for any order to help: the rule is then for the game
([recipes](guides/recipes.md#how-many-records-a-server-can-hold)).

`warnCapacity` tells the game when it is past that rule: it counts the records held across every
instance that shares the server's write window (found through that window, the one table they
share, in a table with weak keys), each at its own renewal period (60 / `renewSeconds` writes a
minute, so a record renewed every 30 s counts as a third of one at 10 s), and warns once per
server, with the count `records.overCapacity`, when they take more writes than 60 + 40 x players a
minute: (60 + 40 x players) x period / 60 records at one period. It looks when a load takes a
record, and again when a periodic save is deferred by the budget, since players who leave lower the
rate. The players are read from the budget port, so a memory world, which has none, is never
warned. The warning is all it does: a server past the rule keeps every guarantee, and loses what
the table of the recipe measures. `budgetReserve` does not enter: the rule is on the rate of the
server, as the bench measured it.

### 7.8 Outage (P5)

When calls fail, sessions stay `Held` and value cannot move: nobody is kicked, updates continue in memory,
and saves are retried with jitter up to the period. When the service returns, the first `Saved`
lets value move again. If another server took the record meanwhile (the player moved), the first answer is
`NotOwned` and the session ends: the progress made on the cut-off server is lost, and nothing else.
No record counts as dead because nothing was written for a long time: after an outage of an hour a
taker still has to see the holder stay still, so a release that was pending cannot be overtaken by
a load that starts from older data, which is how the baseline lost 1516 s in `dataStoreOutage1Hour`.

## 8. Save outcomes

### 8.1 The four outcomes (E1)

| Outcome | Meaning | Lease | Session |
|---|---|---|---|
| `Saved` | The transform's write committed and the call returned it; or a later transform saw it in the key. | restarts at the `leaseStart` of that call | continues |
| `NotOwned` | A transform saw another owner, another epoch, no owner or no record, **and a fresh read confirmed it** (6.5). Nothing was written. | closed | ends, `sessionLost` |
| `Failed` | The call raised with an error that cannot follow a commit: a refusal made before the request left (a full queue, codes 301 to 306), or a value the service refuses (size, shape). The throttle codes of the newer limits are `Unknown` until a real run shows they never land (23.4). | closed until a `Saved` | continues, retries |
| `Unknown` | The call raised with anything else, or gave no answer within `CALL_TIMEOUT_SECONDS`. The write may have landed. | closed until a `Saved` | continues, retries |

`classifyError` holds the table of error codes that mean `Failed`. Anything it does not know is
`Unknown`. A save that says what happened to it instead of succeeding silently is from Scribe
(ericplane); `Unknown` as a fourth answer, not a failure, is from Ledger (XoifaiI).

`saved(id, outcome, revision)` fires once per save, when the call ends.

### 8.2 Resolving `Unknown` at the next read

`lastSession = { session, revision }` is in the record (an idea from Geode, by qvyra). Every
transform of this session reports what it saw there, and `resolveUnknown` settles the pending
revision `r`:

| The next transform sees | Revision `r` was | Then |
|---|---|---|
| owner mine, `lastSession = { mine, r }` | `Saved` | `saveResolved(id, r, "Saved")` |
| owner mine, `lastSession = { mine, n }` with `n > r` | unknown for good | `saveResolved(id, r, "Unknown")`: a later write of this session replaced it, and whether `r` had landed before can no longer be told. Claiming `Saved` here would declare saved a state that may never have been in the key, which the bench caught as a breach of E1. |
| owner mine, `lastSession.revision < r`, **and this new write commits** | `Failed` | `saveResolved(id, r, "Failed")`. The old call can no longer land: the key changed under it, and if the service runs its transform again, the revision check cancels it. |
| the same, but the new call fails too | still `Unknown` | wait for the next one |
| no owner, `lastSession = { mine, r }`, and `r` was a release | `Saved` | `released("Saved")`: a release that landed and raised is recognised (scenario `releaseWrittenButErrored`) |
| another owner or epoch | stays `Unknown` | the session ends. Whether the last save landed cannot be known any more, and is not claimed. |

The retry after an `Unknown` is a new snapshot with revision `r + 1`, not a resend: the data may
have moved, and the write is a complete state either way (E2).

The baseline cannot do this: its record keeps no `lastSession`, so 591 releases of 591 in
`changeOfServer` landed without being reported saved.

## 9. The developer API

Five notions: **slice**, **read**, **update**, **operation**, **observe**.

### 9.1 Shape

```luau
-- KuraTypes.luau (extract)
export type Id = number | string -- a user id, or the id of another kind of record
export type Cleanup = () -> ()

export type Result<R> = { ok: true, value: R } | { ok: false, reason: Reason, detail: unknown? } -- Reason: section 21
export type SaveOutcome = "Saved" | "NotOwned" | "Failed" | "Unknown"

export type Pending<R> = {
    id: string,
    status: () -> "pending" | "done" | "failed" | "unresolved",
    result: () -> Result<R>?,
    awaitAsync: () -> Result<R>, -- yields
    settled: (listener: (result: Result<R>) -> ()) -> Cleanup,
}

export type Migration = { name: string, up: (old: unknown) -> unknown, down: ((new: unknown) -> unknown)? }
export type Serializer<T> = { serialize: (value: T) -> unknown, deserialize: (stored: unknown) -> T }

export type SliceDefinition<T> = {
    key: string,
    default: T,
    studio: T?, -- what a new profile starts with in Studio, instead of `default`
    validate: ((value: unknown) -> boolean)?, -- inferred from `default` when absent
    migrations: { Migration }?,
    serializer: Serializer<T>?,
    maxBytes: number?, -- E7
}

export type OperationDefinition<T, A, R> = {
    name: string, -- unique in the game, "Feature.verb"
    run: (data: T, args: A) -> (T?, R), -- pure; nil refuses, and R then says why
    category: string?, -- for analytics: "Gameplay", "Shop"...
    once: ((args: A) -> string)?, -- an id that makes the operation apply at most once
}

-- The handle of a slice carries every call that takes a function of its data (9.4).
export type Slice<T> = {
    key: string,
    default: T,
    total: (name: string, measure: (data: T) -> number) -> (), -- a quantity that is value
    uniques: (list: (data: T) -> { [string]: boolean }) -> (), -- ids of unique items held (I1)
    operation: <A, R>(definition: OperationDefinition<T, A, R>) -> Operation<A, R, T>,
    update: (id: Id, edit: (data: T) -> T?) -> Result<T>,
    changed: (listener: (id: Id, new: T, old: T, operation: string?, args: unknown) -> ()) -> Cleanup,
    observe: (watch: (id: Id, value: T) -> ()) -> Cleanup, -- every record held, then each change (31.1)
    beforeSave: (collect: (id: Id, data: T) -> T?) -> Cleanup,
}

-- `sample` and `dataSample` are never called: they carry the types of the arguments, of the
-- result and of the slice's data (9.4, 31.1). T defaults to `any` for `Operation<A, R>`.
export type Operation<A, R, T = any> = { name: string, slice: string, sample: (args: A) -> R, dataSample: () -> T }

export type Store = {
    slice: <T>(definition: SliceDefinition<T>) -> Slice<T>,

    read: <T>(id: Id, slice: Slice<T>) -> T?, -- nil when no session is held
    apply: <A, R, T>(id: Id, operation: Operation<A, R, T>, args: A) -> ApplyResult<R, T>, -- `data` (31.1)
    step: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Step,
    edit: <T>(id: Id, slice: Slice<T>, edit: (data: T) -> T?) -> Step, -- an update step (29.4)
    applyAll: (steps: { Step }) -> StepsResult, -- one record, all or nothing, synchronous (31.1, 31.2)
    forPlayer: (player: unknown) -> PlayerHandle, -- the calls above bound to one player (31.4)
    canMoveValue: (id: Id) -> boolean,

    saveAsync: (id: Id) -> SaveOutcome, -- yields
    -- Yields. `mode` "quiet" is the load of a tool: it never asks a holder for its record (7.5).
    loadAsync: (id: Id, cancelled: (() -> boolean)?, mode: LoadMode?) -> Result<Session>,
    waitForLoadAsync: (id: Id, maxSeconds: number?) -> Result<Session>, -- yields, never polls (31.3)
    releaseAsync: (session: Session) -> SaveOutcome, -- yields

    observe: (bind: (id: Id) -> Cleanup?) -> Cleanup,
    signals: StoreSignals,
    host: Host, -- what a module is built on (11.1)
}

export type StoreSignals = {
    loaded: Signal<Id>,
    saved: Signal<Id, SaveOutcome, number>,
    saveResolved: Signal<Id, number, SaveOutcome>,
    canMoveValueChanged: Signal<Id, boolean>,
    sessionLost: Signal<Id>,
    released: Signal<Id, string>,
}
```

How each requirement of section 1 is met:

- **A1.** `read`, `update`, `apply`, `applyAll`, `step`, `canMoveValue` never yield: they work on the
  session's memory. Only `loadAsync`, `saveAsync`, `releaseAsync`, `Pending.awaitAsync` and the modules'
  receipts and transactions wait for the service.
- **A2.** A slice is `key` and `default`. `inferValidator` builds the validator from the default:
  the same type for each field of the template, recursively; an array or a map takes the type of
  the template's first element, and an empty table accepts any storable table. Fields the stored
  value lacks are filled from the default at load; fields the template lacks are kept. Totals and
  uniques are declared on the handle, before the first load (9.4); a field of the definition that
  is not an option is refused.
- **A3.** `runOperation` measures the declared totals and uniques before and after. A change that
  lowers a total or drops a unique id is a **move of value**: it needs `canMoveValue`, or the result is
  `{ ok = false, reason = "NotConfirmed" }` and nothing changes. The developer declares nothing per
  operation; the machine sees it. A plain `update` that lowers a total is refused with an error in
  Studio and in tests, and counted in production. A game with no `totals` never meets any of this.
- **A4.** `run` is `(data, args) -> (new data or nil, result)`. The source is the record, the
  destination is the record (a local operation), another record (a transfer, 11.3) or nothing; the
  amounts are the measured differences of the totals. They are computed, so an operation cannot
  declare an amount it did not move.
- **A5.** `observe` covers loaded and ended; the signals cover the rest. `changed` fires once per
  `update` or operation that returned a new value, synchronously, with the old value, the
  operation's name and its arguments (nil for an update, 31.1).
- **A6.** `Result` everywhere. `Pending` exists only for what crosses a key.
- **A7.** `Slice<T>` and `Operation<A, R>` carry their types; `read` returns `T?`, `apply` checks
  `args` against `A`. No game file needs a cast.
- **A16.** The calls that take a function of a slice's data are methods of its handle, so that
  function needs no annotation; section 9.4 gives the reasons and the one exception.
- **A8.** Section 3, and `testing/`.

Values are immutable: `edit` and `run` return a new value and never change a value anyone else
holds (in copy mode they get a private copy to change). By default every value handed out is
deep-frozen, in Studio and in production alike (`freezeValues`; the cost is measured in
[`values.md`](values.md)), so a mutation in place raises; the writing modes and the checks built
on this are section 19. This is
what makes the snapshot of a save free, `changed` able to give the old value, and the totals
comparable (immutable data and pure commits are from DataForge by PepeElToro41 and from
Kampfkarren's descriptions of uright; the shape of a slice declaration is uright's too). A buffer
cannot be frozen, so a live value never holds one: `checkSlice` refuses it at the edit, a load
refuses it as `Corrupt`, and binary data lives in a string that a serializer stores as a buffer
(`serializers.bytes`, [`values.md`](values.md) section 1).

Reasons a `Result` can carry: `NotLoaded`, `Refused` (the operation returned nil; `detail` is its
result), `NotConfirmed`, `Busy` (the slice is reserved by a transaction), `Closed` (a switch),
`Closing`, `Invalid`, `TooLarge`, `Duplicate` (the `once` id was already applied), `Limited`
(E6), `SeveralRecords`, `Yielded` (game code yielded, 20.3). They form one `Reason` union
(section 21).

**Collisions (A15).** A duplicate slice key or operation name raises at its declaration, and the
message names both places, taken by `callerSite` (the first frame outside the library's own files,
so a wrapper of `testing/` is skipped). A slice key that is the zone of a registered plug-in is
refused by `slice`, and a plug-in whose zone is a declared slice key by `register`, so the order
does not matter. `testing.checkDeclarations(declare)`, from the entry `testing/init.luau`, which
the main entry never loads (so the memory world is not in a game's graph, `entryGraph.spec`), runs the
game's declarations on a test instance and also refuses a slice named like a zone of any official module
(`TestingFormat.MODULE_ZONES`), turned on or not; `checkDeclarations.spec` proves the three
collisions on `bench/fixtures/declareGames.luau`.

### 9.2 What changed from the reviewer's shape, and why

| Reviewer's shape | Here | Why |
|---|---|---|
| free functions `slice(def)`, `operation(def)` | `slice` a method of the instance made by `createStore`; `operation` a method of the slice's handle | The registry of slices and operation names belongs to an instance. Two instances (a game and its tests, or the bench's servers) share no registry, and no module has state at require time but two: the write window and memory stores of the server, kept per engine (`serverShareOf`, 23.4), and the runs of `host.within` under way, by thread (`withinRuns`, 11.2). On the handle, `run` gets the type of its data with no annotation (9.4). |
| first argument `key` | `id` | "Key" already means the slice's key and the data store key. The game gives a player id; only the naming function turns it into a key (N1). |
| `update(...) -> boolean` | `-> Result<T>` | A refusal has a reason the game must tell apart: not loaded, invalid, too large. A6 asks for readable results. |
| `apply(key, op, args, id?)` | `once` in the operation's definition | An idempotency id that a call site can forget will be forgotten. Declared with the operation, it cannot be, and it is in the audit event. |
| `operation { flow? }` | no `flow`; `category` only | Source, destination and amounts are measured from `totals`, not declared. A declared flow can lie; a measured one cannot. |
| nothing for two slices of one player | `applyAll(steps)` | Buying an item lowers coins in one slice and adds the item in another. It must stay synchronous (A1) and be all or nothing; `transact` is neither needed nor synchronous. |
| `transact(id, steps)` on the store | `transactions.transact(steps)`, id made by the module | Transactions are a module; a game without trades does not load it. A caller-made id invites reuse; the id is on the `Pending` for the audit. |
| `observe`, `changed`, `beforeSave` | kept, plus `signals`; `changed` and `beforeSave` on the slice's handle | The reviewer's shape had no way to hear `saved` with its outcome, `sessionLost` or `released`, which A5 lists. Signals follow the owner's convention (a signal, never a callback given at creation). |
| nothing | `canMoveValue(id)` and `canMoveValueChanged` | The interface has to grey a shop out when value cannot move. KeepBlox keeps this confidence internal, which the game then cannot act on. |
| nothing | `loadAsync` returns a session, `releaseAsync` takes it | A release by key lets the handler of an old visit release a new one. `bindPlayers` does both for a game that wants the default. |
| `Receipts.handle`, `Leaderboards.add`, `Switches.get` | `createReceipts(store, ...)` and so on | Modules are built on an instance, as plug-ins (11.1). The verbs are kept: `receipts.handle`, `switches.get`. |
| `run: (T, A) -> (T?, R)` | kept as it is | |
| `saveAsync(key) -> SaveOutcome` | kept | |

### 9.3 A feature using it

The game creates its instance once:

```luau
-- Kura.luau, in the game
local Kura = require("@pkg/kura")

local store = Kura.createStore({
    storeName = "mygame",
})

return store
```

A feature declares its slice and its operations in its own files, and nothing else knows them.
Nothing the library hands out is annotated: the handle of the slice types `data` (9.4).

```luau
-- Coins/CoinsSlice.luau
local store = require("../Kura")

export type Coins = { balance: number }

local CoinsSlice = store.slice<<Coins>>({
    key = "coins",
    default = { balance = 0 },
    studio = { balance = 10000 },
    -- What is value (A3, design 35.7): lowered only through an operation.
    valuables = {
        coins = function(data)
            return data.balance
        end,
    },
})

return CoinsSlice
```

```luau
-- Coins/earnCoins.luau
local CoinsSlice = require("./CoinsSlice")

return CoinsSlice.operation({
    name = "Coins.earn",
    category = "Gameplay",
    run = function(data, amount: number)
        local balance = data.balance + amount
        return { balance = balance }, balance
    end,
})
```

```luau
-- Coins/spendCoins.luau: lowers the total "coins", so the library treats it as a move of value.
-- It can refuse, so it states its results (9.4).
return CoinsSlice.operation({
    name = "Coins.spend",
    category = "Shop",
    run = function(data, amount: number): (CoinsSlice.Coins?, number)
        if data.balance < amount then
            return nil, data.balance
        end
        return { balance = data.balance - amount }, data.balance - amount
    end,
})
```

Using them, synchronously:

```luau
local earned = store.apply(userId, earnCoins, 25)
local paid = store.apply(userId, spendCoins, 100)
if not paid.ok then
    -- "Refused" (not enough, paid.detail is the balance), "NotConfirmed" (value cannot move), "NotLoaded"
    return
end
local left = paid.value -- a number
```

A gift, with the inbox module (11.3). The feature declares the debit, the credit, and the pair:

```luau
-- Coins/giftCoins.luau
local giveCoins = CoinsSlice.operation({
    name = "Coins.giveGift",
    run = function(data, args: { amount: number }): (CoinsSlice.Coins?, nil)
        if args.amount <= 0 or data.balance < args.amount then
            return nil, nil
        end
        return { balance = data.balance - args.amount }, nil
    end,
})

local receiveCoins = CoinsSlice.operation({
    name = "Coins.receiveGift",
    run = function(data, args: { amount: number })
        return { balance = data.balance + args.amount }, nil
    end,
})

return inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })
```

```luau
-- The debit is in memory at once; the delivery is observable.
local gift = inbox.send(fromUserId, toUserId, giftCoins, { amount = 50 })
gift.settled(function(result)
    -- { ok = true } once the gift is durably in the target's record, on any server or offline
end)
```

A system binds to loaded profiles the way the owner's conventions bind to a session:

```luau
store.observe(function(userId)
    local stop = startPassiveIncome(userId)
    return stop -- called when the session ends, for any reason
end)

CoinsSlice.changed(function(userId, new, old, operation)
    CoinsChannel.send(userId, new.balance)
end)
```

### 9.4 Completion and type errors under both solvers

A game is written against the library under the old type solver or under LuauSolverV2, and the
developer must get completion and type errors on every value the library hands out, with no
annotation (requirement A16). What each solver infers was measured with luau-lsp run as a
language server (section 0 of the requirements), and decided four things:

- **Every call that takes a function of a slice's data is a method of the slice's handle**:
  `operation`, `update`, `changed` and `beforeSave` (`total` and `uniques` were, until they became
  the `valuables` of the definition, 35.7). Neither solver types the
  parameters of a function from a generic of the same call: with `store.operation({ slice,
  run = function(data, ...) })`, the old solver lost the types of the fields the body used
  (`balance: any`) and LuauSolverV2 reported an error, even now and then with `data` annotated;
  the same held for `totals` in a slice's definition. On the handle, the type of the data is
  already known, and both solvers type `data` with no annotation.
  `read`, `apply` and `step` take no such function and stay on the instance: their results are
  inferred from the handle they are given.
- **An operation handle's `sample` is required.** It is never called (`carryTypes` raises): it
  carries the types of the arguments and of the result. While it was optional, the old solver
  inferred neither through it, so `apply(id, earn, "ten")` passed and `result.value` had no type.
- **A misspelt option is refused when declared.** Luau accepts an extra field in a table literal
  under both solvers, so `maxBytse = 4000`, or `totals` left in a slice's definition from before
  this change, would be dropped without a word. `declareSlice` and the handle's `operation` raise
  on any field that is not an option.
- **A slice with a named type names it at the call**: `store.slice<<Coins>>({ key = "coins",
  default = { balance = 0 } })`, with no typed local for the default. Both solvers check the
  default against `Coins` (a field of the wrong type or a missing required field is an error),
  accept a default that leaves out an optional field, and type `data` as `Coins` in every method
  of the handle. A slice with no named type keeps `store.slice({ key, default })`, typed by
  its default.
- **What Luau cannot do, and what the developer writes there:**
  - Under LuauSolverV2, a `run` that refuses (`return nil, why`) in one branch and returns new data
    in another states its results, `): (Coins?, number)`. When the expected results of a function
    hold a generic (the result `R`), LuauSolverV2 types them from the first `return`, and `nil`
    there is not a `Coins`. No shape of the API avoids it without a second way to refuse. `data`
    still needs nothing, and an operation that cannot refuse needs nothing either.
  - The arguments of `run` are annotated, `amount: number`: nothing else says what they are, and
    they become the type `apply` checks.
  - Under the old solver, the options of `slice({ ... })` and `operation({ ... })` are not offered
    while typing: its autocomplete gives no expected type to a table passed to a generic call.
    LuauSolverV2 offers them, and a misspelt one is refused when declared under both.

`lune run completion` asks luau-lsp, under each solver, for completion, hover and diagnostics at
the marks of a game feature written with no annotation (`bench/completion/fixtures`), and of a
fixture that records the solver facts above, so a change of the types or of Luau that breaks one
fails the check.

## 10. Loading a record: schema, migrations, corruption

> **Historical.** `createBreaker`, mentioned here, was never built and is no longer promised.

Version 9 of the requirements changes the serializers and migrations of this section: a serializer list and
a migration list per slice, one version number of each per slice in the record, and moves between
slices in the receiving slice ([section 30](#30-serializer-and-migration-lists)). The lists, the numbers and
the load without moves are built (30.12); where this section names migration names or record
migrations, section 30 is what the code does.

`prepareLoad(record, registry)` is a pure function that runs **inside write 1**, on a copy. It
either returns the data the session will hold or a refusal, and on a refusal the transform returns
nil: no lock is taken and nothing is written.

For each slice this build declares, in order: decode with the slice's serializer; run the migrations the
record does not list; fill from the default; validate; check the size. Slices the build does not
declare are not touched.

- **Unknown migration (S3).** If `meta.migrations` lists a name this build does not know, the
  refusal comes before anything else: `NewerData`. An older server refuses a record only when a
  migration really ran on it (the idea is from DataStack, by itzbbbbas).
- **Failed migration (S2).** All migrations of all slices run on the copy; one error refuses the
  load with `MigrationFailed`, the record is untouched, the player is sent away, and the breaker
  counts it. Migrations that run on a copy adopted only when all succeed are from Branch
  (PraxPrix-Studios).
- **Two-step deployment (S3).** A migration with a `down` is *pending* until the switch
  `migration.<slice>/<name>` is on. While pending, a load runs `up` in memory and every save runs
  `down` before writing, so the key keeps the old shape and the name is not listed: servers of the
  previous build still read it. Once the switch is on (it lives in the switches store, so every
  place of the universe sees it), saves write the new shape, list the name, and keep the old value
  of the slice in `meta.premigration` for `PREMIGRATION_KEEP_DAYS`. A migration with no `down`
  applies at once; that is the form for a game before release, where the rule is a reset anyway.
  Migrations with a way back are KeepBlox's (XopoIII).
- **Corruption (I4).** A slice that does not decode or validate refuses the load with `Corrupt`.
  The record stays in the key exactly as it was, which is the quarantine; a copy of the raw value
  also goes to the store `quarantine` under `<key>.<UpdatedTime>`, best effort. A slice is never
  reset to its default by the library. `createBreaker` counts refused loads: above `BREAKER_RATE`
  over `BREAKER_WINDOW_SECONDS` with at least `BREAKER_MIN_LOADS`, loads stop on this server for
  `BREAKER_COOLDOWN_SECONDS` and the counter `loads.stopped` goes out, because a validator that
  refuses everyone is a bug in the build, not in the data.
- **Size (E7).** `checkSlice` measures a slice when `update` or an operation changes it and refuses
  with `TooLarge` over its `maxBytes`. It also refuses a value the data store would refuse or
  change (NaN, mixed keys, holes, invalid UTF-8), and a buffer in the live value, so the refusal
  comes at the edit and not at the save. Player text is stored raw with its author and filtered
  at display, never before it is stored (section 25); the library checks shape, not content. The
  stored form is checked again before and after decoding (section 22).
- **Serializers (S4).** A serializer is two pure Luau functions with no Roblox API, so the same file is its
  Lune decoder. A spec round-trips every serializer. `modules/serializers` builds the serializers of Roblox
  datatypes from the constructors the game hands in, composes them (record, array, map), and
  offers an opt-in compact serializer that packs a slice into one buffer; plain JSON stays the default
  ([`values.md`](values.md)). A size is the length of `HttpService:JSONEncode`, which writes a buffer in base64 or as a
  zstd frame in base64 ([`values.md`](values.md)).

## 11. Modules

### 11.1 The plug-in interface

A module is a function `create<Module>(store, config)` that registers a plug-in on the host
of the instance and returns its own API. The core calls a plug-in at seven points and knows
nothing else about it. The types are in `KuraTypes.luau`, with the public types they are made of.

Each official module is a package of its own (row 41 of the decisions): the folder
`modules/<name>`, whose entry `init.luau` gives that function as `create`, with the tools of the
module and its types. A game installs it from git with pesde only if it wants it
(`docs/installation.md`); the core, `src/`, loads no module. A module reaches the core the way a
third-party plug-in does, through the entry of `Kura` alone: the store, its host below
(`Kura.internal.hostOf(store)`), the types the entry exports, and `Kura.internal` (`src/core/plugin/pluginSurface.luau`), the parts of
the core a module builds on and a game never needs: `readRecord`, `writeRecord`, `stampWritten`,
`foldClock`, `carryKeyInfo` and `RECORD_FORMAT` for a module that writes the record of another
server (the inbox deposit, an order), `fillFromDefault`, `inferValidator` and `BUDGET_FLOOR` for
the shared mode, and the generic helpers of `src/libraries` a module uses. A module requires the
core as `roblox_packages/Kura` and another module as `roblox_packages/<Alias>`: the files pesde
writes on install, which the repository also holds, pointing at the folders of the workspace
(`lune run links` writes them), so the bench runs the modules with no install. The zones each
module owns stay named in the core's `testing/` (`TestingFormat.MODULE_ZONES`), written there as
strings since the core requires no module, and checked against the modules by the bench.

```luau
export type Plugin = {
    name: string,
    zones: { string }, -- the fields of `meta` it owns
    -- Pure, never yields. Runs inside write 2, as many times as the service runs the transform:
    -- what the zone becomes in this write, from the stored zone and the snapshot of memory.
    merge: ((zone: string, stored: unknown, memory: unknown, save: SaveContext) -> unknown)?,
    -- After a write 2 whose call ended, with the zones as its last transform saw them and the
    -- snapshot it carried.
    afterSave: ((session: Session, outcome: SaveOutcome, seen: { [string]: unknown }, save: SaveContext) -> ())?,
    -- During a load, after write 1 and before `loaded`. May yield. False fails the load, and
    -- the record is given back.
    resolveOnLoad: ((session: Session, seen: { [string]: unknown }) -> boolean)?,
    -- A reason to refuse moves of value, for the whole record or for one slice.
    moveBlocked: ((session: Session, slice: string?) -> Reason?)?,
    -- A reason to refuse every change of one slice, whether or not value leaves: a reservation.
    -- Asked by every update, every operation and every `beforeSave` collector. A release waits
    -- a few seconds for a reserved slice that has collectors, so a reservation must end by
    -- itself. One that throws or yields refuses the change with "PluginFailed".
    changeBlocked: ((session: Session, slice: string) -> Reason?)?,
    -- A reason to refuse what goes through a channel now: a closed switch, a rate limit.
    allow: ((session: Session, channel: string) -> Reason?)?,
    -- Before the releases of a shutdown. May yield, a few seconds at most.
    beforeClose: (() -> ())?,
}

-- The write 2 a zone is merged into. `memory` holds the zones of the session as they were when
-- the snapshot was taken: a merge reads these, never the live memory. `written` is for
-- `afterSave`: whether the call that answered wrote the record.
export type SaveContext = {
    session: Session,
    revision: number,
    releases: boolean,
    memory: { [string]: unknown },
    written: boolean,
}
```

**Zones in memory.** A session keeps, beside its slices, the zones of `meta` by name. They start
as the record held them at the acquisition, and a module reads and replaces them through the
host (`zone`, `setZone`). A zone is a value that is replaced as a whole and never changed in
place, exactly like a slice, so the snapshot of a save is a shallow copy of the table that holds
them and costs nothing. The snapshot is taken with the one of the slices, when the call leaves:
a change of a slice and the change of a zone made with no wait between them go out in the same
write. This is what makes "the purchase id and the grant", "the debit and its outbox entry" and
"the credit, its mark and the removal from the inbox" one write each.

**Inside write 2.** `saveTransform` builds the zones of the new record with `mergeZones`: every
zone a plug-in owns is `merge(zone, stored, snapshot)`, every other zone is the stored one. So a
zone the server has no plug-in for is carried through every write unchanged, and a place of the
universe that does not load a module never destroys that module's data. An owner zone is merged
as "what memory holds" (with whatever the module wants to keep from the key, such as the larger
of two sequence numbers); a third-party zone is merged as "what the key holds, less what this
write carries the effect of". The save never takes a third-party zone from memory. The three
writes of section 6 are unchanged: the merge is one more pure step of the same transform, and
is evaluated again at every run.

**After a save.** `afterSave` is called for every write 2 that ended, whatever its outcome, with
the zones its last transform saw in the key (none when no transform spoke) and with the
`SaveContext` of that write. When the write ends the session (`NotOwned`, or a release that is
`Saved`), the session leaves the tables of the instance first, the plug-ins are told of the
save, and only then is the end announced: a module finds the session no longer held in both
calls, and hears of the write before the end.

A save answers `Saved` in two rows of write 2 where the call wrote nothing: the key already held
this revision, or a release of this session (6.2). The zones seen are then all the key holds, and
the snapshot of this call was merged into nothing. `SaveContext.written` tells the two apart, so
a module never takes what its snapshot asked for as stored on the word of such a save.

**Reserved slices.** A plug-in that answers a reason to `changeBlocked` for a slice keeps every
change away from it: `update` refuses without calling its edit, an operation is refused whatever
it moves, through `apply`, `applyAll`, `host.apply` and `host.steps` alike, and the `beforeSave`
collectors of the slice are not called for that save, so what they hold stays with them for the
next one. `moveBlocked` only blocks moves of value; a reservation is for a module that stored a
future state built on the slice as it is, and must find it unchanged (11.4).

Three rules keep a reservation from costing more than it protects:

- **It ends by itself, and soon.** Holding back the output of a collector is unsound (it is a
  whole value, computed before the steps the reservation waits for), so a collector is either
  called or not, and the last call is the save that releases. A release therefore waits a few
  seconds for a reserved slice (7.2), and a module frees a slice the moment nothing is left to
  apply on it: the transactions module does when its steps are in memory or its abort is known,
  not when a saved write resolved the record.
- **Only its owner goes through it.** `host.steps(..., "decided", counterpart, by)` runs steps for
  the plug-in `by`, the very table it registered, and only on slices that plug-in reserves at
  that instant; anything else is refused with `NotReserved`. `host` is public, so without this
  any game code could move value past a read-only switch by asking for decided steps. The core
  skips the `changeBlocked` of that one plug-in for those steps; every other reservation still
  refuses them, and the reservation stands for everybody else while they run, a listener of the
  steps included.
- **A plug-in that throws is not a lease.** A `changeBlocked` that throws refuses the change with
  `PluginFailed`, counted (`plugin.changeBlockedFailed`) and reported with its stack. It used to
  answer `NotConfirmed`, which modules treat as something that passes with the next saved write.

**Steps are kept, then told.** `applySteps` writes every slice of the steps before it calls any
listener of `changed`. A listener that changes a slice a later step also changed is no longer
written over, and a save a listener starts finds the record as all the steps left it.

**The host.** What a module reaches the core through, `Kura.internal.hostOf(store)`:

| Member | What it is |
|---|---|
| `register(plugin)` | Before any record is loaded. A name and a zone belong to one plug-in; a field of the core is no zone; a plug-in that owns a zone has a `merge`. |
| `recordOf(id)`, `locate(record)` | The name of a record between records, `"<kind>/<key>"`, and where it is stored. |
| `sessionOf(record)` | The handle of the session this server holds on a record, from `loaded` until a release is asked for. |
| `isHeld(session)` | Whether that very session still holds its record: from `resolveOnLoad` to its end. |
| `reloading(id)` | Whether the library may be loading that id again by itself after a teleport that did not happen (E9), from the call to teleport until its reload answered: `bindPlayers` waits for that reload instead of starting a second load, and tells it from a load of the game. |
| `zone`, `setZone` | The zones of a session in memory. |
| `apply(session, operation, args, counterpart, origin)` | A named operation on the memory of a session, with what it moved: the differences of the totals, the unique ids in and out, the totals after. `origin` (`debit`, `credit`, `restore`) is what the game's `allow` hooks see; a `credit` is never asked about (A14). A name this build does not declare answers `UnknownOperation` and an operation that throws answers `Raised`: nothing raises, because the name and the arguments may come from a record another build wrote. |
| `within(origin, run, settle)` | Runs `run` with every operation and update it applies in this thread counted as coming from `origin`: the receipts module grants a purchase through it, as a `receipt`, which no `allow` hook is asked about. Answers the `Failure` of `run` (raised or yielded) and whether it changed the memory of a session, a slice or a zone (`setZone` counts: a gift in the outbox is a change). `settle` gets the same two answers, and no save of the instance takes its snapshot before it returned, even a save `run` started at once (`inbox.send` asks one): the purchase id `settle` records leaves in the same write as the grant (T5). |
| `steps(session, steps, mode, counterpart, by)` | Named operations on the memory of a session, all or nothing, with the slices they touch. `"trial"` keeps nothing and tells nobody: the answer says whether the steps would be accepted now. `"decided"` keeps them without asking the plug-ins whether value may leave, for steps whose move a prepare decided and a write made durable: it is accepted only for the plug-in `by` and on slices that plug-in reserves (see "Reserved slices"). The lease of the core is asked in both modes; decided steps ask only its time, not whether the session releases or the server closes, and are kept on a releasing session, whose release waits for them (11.4). The game's `allow` hooks are asked about trial steps, as about a `debit`, so a hook that refuses a trade refuses it before anything is prepared; they are never asked about decided steps, which complete what a prepare accepted, as a `credit` does (A14), and which no size limit of the library refuses (11.4, "Decided steps and the size limits"). Never raises, as `apply`: an operation that throws answers `Raised` with its `Failure` as the detail. |
| `supports(hook)` | Whether this core calls the member of `Plugin` of that name. A module that cannot keep its guarantees without a hook asks before it registers. |
| `canMoveValue(session)` | The lease check of 7.3, with the plug-ins' `moveBlocked`. |
| `ended(listener)` | A session that was acquired ended, however it ended. |
| `saveAsync(session)` | The `saveAsync` of the store, by handle: the outcome of a save whose snapshot is taken after the call. |
| `allow(session, channel)` | The first reason a plug-in gives to refuse a channel (`shop`, `gifts`...), or nil. |
| `closing()` | True once the shutdown began. |
| `services`, `strict` | The ports of section 3, and whether a defect is a failure (Studio and tests) or a count. |

A handle is the `Session` that `loadAsync` returns: `{ id, sessionId, record }`, one table per
session. Every call takes a handle and never an id, so a late call about an older session finds
nothing, whatever holds the record now.

**`saveAsync` and the snapshot.** The lane of 6.4 serves a request by the call it starts or by
the queued one it joins, and a call takes its snapshot when it leaves. So the save that answers a
request always took its snapshot after the request: a module that changes memory and then asks
for a save is answered about a write that carries its change, never about the one that was
already in flight.

**What listeners are told.** An `applied` event carries the record, the session id, the
counterpart given to `host.apply` and the totals of the slice after the operation, so the audit
builds its event from the event alone.

**Moves of value.** `moveRefusal` is the one question "may value move": `Closing`, then the
lease (`NotConfirmed`), then the first reason a plug-in gives. `apply` and `applyAll` refuse with that
reason. What a plug-in closes is announced through `canMoveValueChanged` with the next save or lease
timer, at most one period late; the answer itself is always computed at the call.

**Shutdown.** `closeSessions` marks the server closing, then runs every `beforeClose` at the same
time and waits for them at most `PLUGIN_CLOSE_SECONDS` (5) before the releases.

The modules still take the services they need for their own timers as plain functions
(`report.warn`, `tasks.spawn`...) where they did (switches, audit), so they run on a manual clock
in their specs; receipts, inbox and drops read `host.services`.

**The public hooks (A14).** A game reaches two of these points without a module.
`store.allow(hook)` adds a hook that `askAllow` runs before every operation (in
`applySteps`, so `apply`, `applyAll` and a module's `host.apply` alike, with its counterpart) and
every plain `update`: a `Request` (`id`, `record`, `slice`, `operation`, `args`, `counterpart`,
`origin`, `mandatory`) in, a `Reason` or nil out. `origin` is `game`, or what the module says (`debit`,
`restore`), or `receipt` in the thread of a grant (`host.within`); a `credit`, a `receipt` and an
`order` are asked with `mandatory = true` and their answer is ignored (since 2026-12-03; before,
they were not asked at all), since a refusal there could only block a sender's entries for good,
park them, or answer NotProcessedYet to a paid purchase at every retry. The first reason refuses the call
before anything runs; a hook that raises goes through `askHook`, is reported and refuses
nothing. No request is built while no hook listens. `slice.allow(hook)` is that hook filtered
on `request.slice`, in the same list: every allow hook, of the instance or of a slice, is asked
in the order it was added and the first reason wins; a plug-in's `changeBlocked` comes before
them in an `update`, and after the `run` of an operation, so the first to refuse names the reason.
`signals.applied` is the hook after: the
`Applied` event of an operation. A plugin is a package of its own built on these two and
nothing else (`modules/rateLimit`, E6); `docs/guides/writing-a-plugin.md` says when a rule is a
hook, a plugin or a module. The yield check of these hooks comes with `callGame` (20.3).

### 11.2 Receipts (T5, T6)

**Zone.** `meta.receipts`, owner zone: purchase id to order of arrival, trimmed to the
`RECEIPTS_KEPT` most recent.

**API.** `receipts.handle(productId, operation, argsOf)` binds a product to a grant operation.
`receipts.processAsync(receiptInfo)` is what the game gives to `ProcessReceipt`: it answers the name of
the item of `Enum.ProductPurchaseDecision`, since the library names no Roblox enum.
`receipts.handleWith(productId, grant)` binds a product to a grant the game writes itself, which
is where a purchase for someone else plugs in (below). Both return the function that removes the
binding; binding a product again replaces its handler with a warning (31.5).

**What the module knows to be saved.** The purchase ids the load saw in the key, and those of
every write of the session that answered `Saved`: what its transform saw in the key together
with what its snapshot carried (`afterSave`). It never infers a save from anything else. The
purchase ids of memory are the zone of the session (11.1), so they go out with the snapshot of
every save. In the write, the zone is the union of the stored receipts and those of the
snapshot, trimmed to the most recent: a write can never remove a receipt the key holds.

**Protocol.**

1. The server closing, no held session for the buyer, `canMoveValue` false, or the channel `shop`
   refused by `allow` (the switch `shop` off): answer `NotProcessedYet`.
2. The purchase id is in the receipts **as last saved**: answer `PurchaseGranted`.
3. The purchase id is in memory but not saved yet: go to 5.
4. Apply the grant in memory and add the purchase id to the zone, with no wait between the two.
   The receipt and the grant are one change of memory, so they are in the same snapshot and the
   same write.
5. `host.saveAsync`. `Saved` by a write that carried the purchase id: answer `PurchaseGranted`.
   Anything else: answer `NotProcessedYet`.

**Failure behaviour.** A grant that cannot land is never acknowledged. If the save was `Unknown`
and had landed, the platform asks again and step 2 answers. If the session is lost, the grant goes
with the memory, was never durable, and the platform asks the next server. The purchase id in the
profile and the answer only after a durable write are ProfileStore's pattern (MadStudio), made safe
by Scribe's awaited save (ericplane); returning `NotProcessedYet` and never writing elsewhere is
Kampfkarren's advice.

**A purchase for someone else** grants through a transfer (11.3): the debit operation is empty and
the outbox entry is in the same write as the receipt. The answer is `PurchaseGranted` once that
write is `Saved`; the delivery follows T3.

**A grant that reaches another instance is refused.** The one write of step 4 belongs to the
instance the module was made on. A grant that changed a record of another instance (a world of the
worlds store, from the receipts of the players store) would leave in a write of that instance:
a crash between the two saves loses the purchase once acknowledged, and a session of the first
lost after the second saved grants it again on the next server. No write can carry both without a
cross-instance transaction, so the change is refused where it is made: `runWithin` records its
thread with its instance (`withinRuns`), and every other instance raises before it keeps a slice
or a zone from that thread (`refuseForeignChange`). The grant changed nothing, the receipt answers
`NotProcessedYet` and the warning names both instances (review m145, point 3, the last spec of
`processReceipt.spec.luau`). A thread the grant spawns is not seen; the documentation of
`handleWith` says a grant never spawns.

**One ProcessReceipt per server.** Roblox keeps one callback: a second assignment replaces the
first, so two stores whose scripts each assign it leave the products of one with no module. The
game assigns it once and hands each receipt to the module whose `products()` holds its product
(the receipts page, example `receiptsTwoStores`). A receipt handed to a module with no handler
for its product, while another receipts module of the server has one, answers `NotProcessedYet`
and warns, naming both stores (`warnMisrouted`, the modules of a server known by their shared
window, `serverReceipts`). The assignment itself is the game's and the library cannot see it.

**Refund (T6).**
 The refund webhook is outside the game. It ends as a support order
`{ kind = "apply", operation = "<withdrawal>", args }` in `meta.orders`, keyed by the refund id.
The owner applies an order like an inbox entry (below): effect and removal in one write. Built
in 33.1: `orders.refundAsync` places the order `refund/<purchase>`, so a refund delivered twice is one
order, and the owner refuses it with `NotGranted` when its receipts do not hold the purchase.

### 11.3 Inbox and transfers (T1, T3, T4)

**Zones.** Owner: `sent`, `applied`, `sentFloor`, `appliedFloor`, `outbox`, `parked`. Third
party: `inbox`.

**API.** `inbox.transfer({ name, debit, credit })` pairs a debit operation with a credit operation.
`inbox.send(fromId, toId, transfer, args) -> Pending<nil>`.

**Protocol.** This is the transactional outbox, with a per-pair sequence number in place of a set
of applied ids, so what a record remembers is one number per partner.

1. **Debit, in memory.** `send` checks `canMoveValue`, the switch for the transfer's channel, the
   player's rate limit (E6) and `OUTBOX_MAX_ENTRIES`. It runs the debit; the totals' differences
   become `amounts`. In the same change of memory the entry `outbox["<target>#<seq>"]` is added,
   with `seq` the larger of the number after the last one of the pair and the time of the send in
   milliseconds, and `after`, the `seq` it follows (0 for the first of a pair that never started,
   none for a pair the source forgot, see "Bounded memory"). The pair's start is `sent[target]`,
   else the larger of the creation time of the source key in milliseconds and `sentFloor`: a
   record erased and created again never reuses a number a target applied from the old record.
   The stored entry holds `after`, the operation, its arguments and the non-empty `amounts` and
   `uniques`: the source, the target and `seq` are in its key and in the record that holds it.
   A refusal settles the `Pending` at once.
2. **Debit durable (T1).** A save is asked for at once. Nothing leaves the source until that save
   is `Saved`: the debit and the outgoing entry are then in the key, in one write.
3. **Deposit, strictly in sequence.** An entry is sent to its target only when **every entry
   of the same pair with a lower `seq` was confirmed delivered**. The owner and the sweeper
   follow the same rule. `applied` is one number per pair: an entry deposited ahead of an earlier
   one is credited, the number moves past the earlier one, and that one is then refused as
   already applied, its value lost (`broken/Transfer_DepositOutOfOrder`, six states).
   - Target held by this server: the credit is applied to its memory directly (step 4), and the
     source's entry waits for the target's next `Saved`.
   - Otherwise `depositTransform` on the target's key: cancel with `AlreadyApplied` when
     `seq <= applied[source]`, with `AlreadyThere` when the entry is in the inbox, with `InboxFull`
     over a quota, with `Erased` on an erased record; else add the entry. A key that does not exist
     gets a record with no owner and the entry.
   - `AlreadyApplied` and `AlreadyThere` count as delivered. `InboxFull` and failures are retried
     per `DELIVERY_RETRY_SECONDS`.
4. **Credit, by the target's owner.** `afterSave` and `resolveOnLoad` see the inbox. For each
   source, entries with `seq > applied[source]` are applied in ascending order: the credit
   operation runs on memory and `applied[source] = seq` is set in the same change. The owner's next
   write then carries the credit, the new `applied`, and an `inbox` without every entry at or below
   `applied`. **Credit, mark and removal are one write.**
5. **Acknowledge.** When the deposit is confirmed, the source removes the outbox entry in memory;
   its next save makes that durable. The `Pending` settles `done` at the confirmation.

A credit that cannot be applied (its operation is unknown to this build, refuses, or raises) is
moved to `parked` with `applied` advanced, in the same write: the pair is not blocked and the value
is not lost; support can apply it by an order.

Conservation is checked where it can be: the credit must raise the same totals by the `amounts` of
the entry. A mismatch is an error in Studio and tests and an audit event in production.

**Sweeper.** `deliverOutbox` runs while the source is held (retries), and in `resolveOnLoad` when a
record is loaded with an outbox, before anything else. `tools/sweepOutbox` does the same from
outside for a list of keys: it reads a record nobody holds and deposits its entries, the lowest
`seq` of a pair first and the next only once that deposit is confirmed, stopping on the first
that is not. It cannot acknowledge, and does not need to, because a later deposit by the owner
answers `AlreadyApplied`.

**Failure behaviour.**

| Crash or failure | What is left | Why it is safe |
|---|---|---|
| before the source's save | nothing durable | the debit was memory only |
| after the source's save, before the deposit (`giftThenCrash`) | debit and outbox entry in the source's key | delivered at the next load of the source or by the sweeper; value is in transit, not lost, never doubled |
| deposit landed, call raised | the entry in the inbox, the source unsure | the retry answers `AlreadyThere` or `AlreadyApplied` |
| after the deposit, before the acknowledgement | entry in both | redelivery is refused by `seq`; the acknowledgement follows |
| target's owner crashes after the credit in memory | inbox entry still stored, `applied` not advanced | the next owner applies it; the first application was never durable |
| late redelivery after the entry was consumed | `seq <= applied[source]` | `AlreadyApplied` |
| stale source server | its save is `NotOwned` | step 2 never completes, nothing is deposited |
| target's record restored from a backup | `applied` is the larger of the two (X2) | an old entry cannot be applied again |

**What a game does with it.**

- *A gift* is a transfer. Scribe's outbox for gifts (ericplane) is the origin of this module.
- *A dropped item* stays in the dropper's record, marked as on the ground, until someone picks it
  up; the pick-up is a transfer from the dropper to the picker. An item on the ground thus belongs
  to a key at every instant (T1), and comes back to its owner if nobody takes it.
- *A deposit into a world key* (T4) is a transfer to a record of another kind. A world record that
  a server holds is a session like any other (P1 to P3). A record no server holds for long (a
  shared chest) collects entries in its inbox, and is compacted by a short session: acquire, apply
  the inbox, release.

Not in version 1: returning an entry to its sender when the target can never take it.

**Bounded memory.** A record that trades with many players would keep one number per partner for
ever in `sent` and `applied`. Both are bounded, behind one floor each, such that forgetting a
partner never lets an entry apply twice nor be lost.

- *Sender side.* After a send, `sent` keeps the `SENT_KEPT` (20) most recent targets; an older one
  with an entry still in the outbox is kept. Each target forgotten raises `sentFloor` to its
  number, in the same change of memory. A later send to it starts above `sentFloor` and carries
  no `after`, so it is never credited in memory: it goes through the target's key, where the
  deposit rules below decide. Numbers stay increasing per pair, because they start above every
  number the source ever gave.
- *Target side.* After a `Saved` write and after the load, the owner forgets a source when three
  facts hold: its number is older than `APPLIED_KEEP_SECONDS` (30 days, the window W), the key
  holds that number (`savedApplied`), and this session gave it no credit within W. Each source
  forgotten raises `appliedFloor` to its number, in the same change of memory. The key holding
  the number means the write that stored it also dropped every inbox entry at or below it.
- *Deposit and credit.* For a source the target does not remember, `depositTransform` refuses an
  entry at or below `appliedFloor` with `TooOld` (it may be one the target applied), and takes one
  above it, unless `APPLIED_MAX_PARTNERS` (200) sources are already remembered, which gives
  `InboxFull`. A credit in memory needs `after` equal to the remembered number, and for an unknown
  source a number above the floor. The owner credits an inbox entry of an unknown source whatever
  the floor: it was deposited above the floor of its time. A merge drops a partner that only the
  key holds at or below the snapshot's floor, and takes the larger of the two floors.
- *Why nothing applies twice.* An entry the target applied either has its source still in
  `applied`, and is refused by `seq`, or its source was forgotten, which raised the floor to at
  least its number, and is refused as `TooOld`. The floor never goes down (the merge takes the
  larger), and the inbox drops entries only at or below an explicit `applied`.
- *Why nothing is lost.* An entry is refused only at or below the floor. A floor reached `f` at a
  time `t` only from a number older than `t - W`, and numbers are send times, so every number at
  or below the floor was sent more than W before. A gift sent within W of its deposit is never
  refused. A source's own pair starts above its `sentFloor`, so a forgotten target meets only new,
  larger numbers. The `creditedAt` rule covers the entry that waited long and was credited with
  an old number: its source is not forgotten before its sender saw the credit, or the sender's
  next look would meet the floor and leave an applied entry in its outbox.
- *The limit.* An entry whose deposit waits longer than W (a source offline for more than 30
  days with an entry not yet delivered, while the target forgot it) is refused `TooOld`: it stays
  in the source's outbox, in the key, reported by `inbox.tooOld` and by the `Pending` with the
  reason `TooOld`, never credited twice. Support can apply it by an order.
- `parked` keeps at most `PARKED_MAX_ENTRIES` (50): a credit refused when it is full answers
  `Later` and stays in the inbox, not applied.

The bench scenario `purgeUnderLoad` runs twelve players on three servers who give to each other
for fifteen minutes with `sentKept` 2 and a window of 300 seconds, through failed, landed and
delayed writes and a crash, about 90 partners forgotten a run: T1 and T3 hold on the keys at
rest. Two bites prove the checker sees a wrong purge: a window of 0 loses gifts on their way
(T3), and a purge that never writes its floor credits a gift twice (T3,
`createPurgeStory.spec.luau`).

### 11.4 Transactions (T2, T6)

For what must change in several records or not at all: a trade. The protocol is DataForge's two
phases with a decision marker (PepeElToro41), driven by Ledger's named operations (XoifaiI): each
participant's change is a list of steps, not a function over a profile. The decision in one key
that any reader can finish is Percolator's.

**Scope in version 1.** Every participant is a record whose session the coordinating server holds
with value free to move. A trade between two players on the same server, or between a player and a world
record that server holds. Value that must cross servers goes through the inbox.

**On the surface of version 7.** The plug-in declares `movesValue`, so an `unlocked` instance
refuses the module (18.2). Its refusals are reasons of the one `Reason` union: `Busy` for a
reserved slice, `Aborted` for a transaction that changed nothing (the detail says why),
`Unresolved` while the outcome is not known, and the core's own (`NotLoaded`, `NotConfirmed`, `Closing`,
`Invalid`, what a step is refused with). Its steps run through `host.steps`: the game's `allow`
hooks see the trial of each participant and can refuse the trade there, and are not asked again
once it is decided (11.1). Every error it catches goes through `safeRun`, and its phases are
events of the log (26).

**Zones and keys.** `meta.tx` in each participant, at most one (one transaction at a time per
profile). One **decision record** per transaction, in the decision store (below, "The built-in
decision store"), under the transaction id:

```luau
export type Decision = {
    state: "committed" | "aborted",
    participants: { string },
    acknowledged: { [string]: boolean },
    by: string, -- session that decided
    at: number,
}
```

The transaction id is `"<jobId>.<n>"`, with `n` counting the transactions this server starts,
every instance together, on the write window the instances of the server share (23.4), as the
session ids count the loads (7.2). A decision key keeps the decision it holds whoever wrote it, so
two instances that share a decision store (two stores, each with `storeName = "TradeDecisions"`)
counting apart would both name their first transaction `"<jobId>.1"`, and the second, refused at
its prepare, would adopt the commit of the first (review m145, point 2, the last spec of
`startTransaction.spec.luau`). Since the review of 2026-12-04 a decision is adopted only when it
names the participants of the asker, in any order: one that names others is another
transaction's under the same id (services that repeat a job id, a decision store two games
share), left as it is and answered `mismatched` (below, "A decision this build cannot read").

**Protocol.** `transactions.transact(steps) -> Pending<nil>`.

0. **Local.** Check the switch of the channel, `canMoveValue` and the absence of a `tx` for every
   participant, in key order. Run every step on memory with `runOperation`, without committing:
   this gives, per participant, the future value of each slice touched. Any refusal ends here with
   nothing written. The slices touched are **reserved**: `update` and operations on them answer
   `Busy` until the steps are in memory or the abort is known (11.1, "Reserved slices"). Other
   slices keep working.
1. **Prepare.** For each participant, write 2 now, with `meta.tx = { id, participants, future }`.
   The current value of the reserved slices stays in `data`, untouched, beside the future one (the
   heart of DataForge's design: an abort has nothing to undo). All must be `Saved`.
   `mergeTransaction` **refuses a prepare for an id the key holds in `meta.resolved`**: a copy of
   a prepare that lands after the record applied the transaction, under a commit marker that is
   still there, would store a future state built on the new value, and the next reader would apply
   it a second time (`broken/Transfer_PrepareIgnoresOutcome`). The revision check of write 2
   refuses the same copy as long as a prepare is an owner's write; the recorded outcome does not
   depend on that.
2. **Decide.** One `UpdateAsync` on the decision key, `decideTransform`: if the key is absent,
   write `committed` (or `aborted` if a prepare was not `Saved`, the switch went off, or
   `TX_ABORT_SECONDS` passed); if it is present, keep it. The stored state is the decision,
   whoever wrote it. An unknown outcome is retried; the transform is the same compare-and-set, so
   retrying is harmless. `canMoveValue` is checked again for every participant just before the
   commit is asked for, which narrows the window of a coordinator that froze after its prepares.
3. **Resolve.** The decision read in step 2 is used for one thing only: as the argument of the
   coordinator's own write 2 on each participant, asked for at once. In that write
   `mergeTransaction` looks at the stored record:
   - `tx` with this id is there: `committed` puts `future` into `data`, `aborted` drops it; `tx`
     is removed and `resolved[id]` records `applied` or `aborted`, all in this write;
   - `tx` is gone and `resolved[id]` is there: another server resolved it; nothing changes;
   - neither (the prepare never landed): `resolved[id] = aborted` is recorded.
   A save that holds no decision for a stored `tx` carries it through untouched. A participant
   whose release began before the decision gets no write of its own: the decision is put in its
   memory all the same, while its session is acquired, and its release, which waits for the
   reserved slices (7.2), is that write. It is the same owner's write 2 with the same merge, so
   the protocol does not change; only a release whose snapshot left before the decision still
   carries the `tx` for the next owner.
4. **Apply in memory and report.** When a participant's resolve is `Saved`, memory follows what
   that write found: the future values replace the reserved slices (`changed` fires) or are
   dropped, and the reservation ends. **The `Pending` settles from the participants, never from
   the decision key**: `done` when every resolve was `Saved` and found or recorded `applied`,
   `failed` when every one found or recorded `aborted`, and `unresolved` otherwise (a participant
   whose session was lost, a write whose outcome is unknown). An `unresolved` transaction settles
   later from `meta.resolved[id]` of the participants, read fresh: an outcome recorded in a key
   never changes.
5. **Acknowledge and remove.** When the coordinator has `Saved` the resolve of every participant,
   it removes the decision key. A participant resolved by another server acknowledges with
   `acknowledgeTransform` (`acknowledged[key] = true`), and whoever completes the set removes the
   key. This holds for abort markers as for commit markers.

**Why the report does not come from the decision key.** An earlier draft settled the `Pending`
when the decision was read. Once a marker can be removed, an absent key is ambiguous, and a
decision that lands late on an absent key creates a marker again. TLC found both directions: a
late abort recreated after both participants applied and acknowledged, so the coordinator's retry
read `abort` for a trade that happened; and a coordinator slow between its prepares and its
decision, whose commit lands on a key removed after both participants were lifted and dropped, so
it read `commit` for a trade that did not (`broken/Transfer_ReportFromMarker`, 22 states). In
every such trace the keys agree with each other; only the report was wrong. With the report taken
from the participants, the model also shows that removing an abort marker on acknowledgements is
safe.

`meta.resolved` keeps the last `TX_OUTCOMES_KEPT` outcomes of a record. Dropping an old one is
safe for prepares, which the revision check refuses anyway, and can only turn a very late report
into `unresolved`.

**A decision this build cannot read** (review of 2026-12-04). A decision key that holds a value
`readDecision` cannot read (a later format of the decision, a store the game gave that holds
something else) is never written over: `decideTransform` writes nothing and answers `unreadable`.
A decision that names other participants than the asker's is not adopted either, and answers
`mismatched`: an id used twice. Either way a load fails, counted
(`transactions.decisionUnreadable` or `decisionMismatched`, then `loadUndecided`) and reported,
as for a pending state it cannot read; a coordinator settles `unresolved` and asks again, as for
a store it cannot reach, and decides once the other transaction's key is removed. Written over,
a commit met by an older server during a rolling update turned into the abort a load asks for,
with the other side of the trade applied; adopted, another transaction's outcome decided this
one.

**Decided steps and the size limits** (review of 2026-12-04). The steps a prepare accepted and
the decision committed always apply: no soft limit of the library refuses them, neither the
slice's `maxBytes` nor the record's `RECORD_MAX_BYTES` (23.5). The trial of step 0 asks both, where
a refusal costs nothing. After it, the reservation keeps the slices the steps touch as they were,
but not the other slices of the record, which the game may grow between the prepare and the
resolve. With the record's check on decided steps, a trade could commit on a record at 2.9 MiB,
the record reach its 3 MiB before the resolve, and the committed steps answer `TooLarge`: a
refusal that does not pass by itself, so the trade stayed stuck, one side applied alone, and
every later load of the record ran the same steps on the same data and failed. So `applySteps`
skips both size checks in the mode `"decided"`, and only there.

What still holds: the save measures the record against the value limit of the service (4 MiB)
at the write itself, as it always did (23.5); the mebibyte between the two limits is what the
steps of a trade grow into. A load that resolves a committed transaction applies the steps the
same way (`resolveInMemory`, `applyDecision`), so a record whose other slices grew while it was
prepared loads. Nothing is copied and nothing is dropped: the steps run once, on the slices as
they are, and a record over its soft limit afterwards is the case 23.5 already handles (every
slice may shrink, none may grow). Considered and left: keeping the growth of the steps as
headroom from step 0 to the resolve, which refuses other slices' growth into it. It holds the
same rule with more state to keep right, and still needs the skip at a load, where the stored
record can be anything a build wrote.

**Meeting a prepared record.** `resolveOnLoad` of a server that acquires a record with `meta.tx`:

1. Run `decideTransform` with `aborted`: **if nobody decided, the abort is written first**, in the
   decision key, before the lock on the record is used for anything. This is the rule Silo
   (ratplier) shows the need for: lifting the lock of an undecided transaction without writing the
   abort lets it commit on the other side alone.
2. Resolve as in step 3 above, with what the decision key says: the next write 2 adopts `future`
   or drops it, removes `tx` and records `resolved[id]`.
3. Acknowledge as above. If the decision store cannot be reached, the load fails and the
   session is released with `tx` untouched.

**The one invariant of the marker.** A decision record is removed only after every participant was
seen clean, by its owner's `Saved` write or by the sweeper inside a session. So a `committed`
marker always outlives every prepared participant, and an absent marker can only mean undecided or
finished. A decision that lands late, after another was written, finds the key present and keeps
what is there. A decision that lands late after everything was resolved and the key removed
creates a marker again. It changes nothing: every participant holds its outcome in
`meta.resolved`, so no prepare for that id is accepted any more, nobody reports from the marker,
and the sweeper finds every participant resolved and removes it.

**Sweeper (T6).** `tools/sweepTransactions` lists the decision keys older than `TX_SWEEP_SECONDS`.
For each participant it takes a short session through the quiet load (7.5), which resolves and
cleans it as any load does, then acknowledges. An erased record counts as acknowledged. A record
held by a live server is left to that server: the quiet load writes no release request, and takes
a held record only inside write 1, on the holder it watched stay still for a lease.

**Failure behaviour.** Checked at every step by `transactionInterleaved`, with a crash, a
concurrent writer and a contender.

| Failure | What is left | Outcome |
|---|---|---|
| crash before any prepare | nothing | no transaction |
| a prepare is `Failed`, `Unknown` or `NotOwned` | some records prepared, perhaps one the coordinator is unsure of | the coordinator decides `aborted`; a prepare that had landed is dropped by the resolve write, and one that lands late is cancelled by the revision check |
| crash after prepares, before the decision | records with `tx`, no marker | the first server to load one writes `aborted`, then drops |
| coordinator slow, a taker aborts first | marker `aborted` | the coordinator's commit keeps the marker, reads `aborted`, and its resolve drops |
| coordinator frozen after its prepares, both records taken and lifted, marker removed, then its commit lands | a `committed` marker nobody refers to; both keys hold `resolved[id] = aborted` | the coordinator's resolve is `NotOwned` or finds `aborted`: it reports `failed` or `unresolved`, never `done` |
| a prepare lands late, after the record applied the transaction | `resolved[id]` in the key | the prepare is refused; nothing is applied twice |
| decision landed, call raised | marker present | the retry reads it |
| crash after `committed` | marker and prepared records | each next owner adopts `future`; no state in between is ever served, because a load does not finish before the resolution |
| a participant's session is taken during the transaction | its prepare or resolve write is `NotOwned` | before the decision: abort. After it: the taker resolves that record from the marker |
| shutdown during a transaction | `beforeClose` waits for the decision within the budget; a release waits for a reserved slice (7.2), so a decision that comes meanwhile is put in memory (an abort asked, the steps of a commit applied) and the release writes it; else records are released with `tx` | the release resolves the record as the resolve write of step 3 would; one that left before the decision keeps the `tx`, and the next owner resolves. A trade cut by a shutdown cannot end applied on one side |
| double fault: prepare reported failed but landed, then the resolve write fails | `tx` stored, marker `aborted` | `data` was never changed by the prepare, so there is nothing to put back; the `tx` is dropped by the next write that knows the decision. A journal cleared without restoring the data cannot happen, since no data was changed |
| the same sword in two trades | the second `transact` finds a `tx`, or a reserved slice | `Busy` |
| switch `trades` turned off mid-way | checked at step 0 and again before step 2 | abort |

Cost for two players: two prepares, one decision, two resolve writes, one removal. The prepares and
the resolve writes are full saves, so they also renew the lease.

**The built-in decision store** (2026-12-02). A game no longer builds the store of the decision
keys: `createTransactions(store)` makes one, and `config.decisions` still takes a store of the
game's own (`DecisionStore`: `update`, `remove`, `read`).

- *Where.* A data store of the instance, named by the naming function like the stores of the
  records (N3): `<storeName>.decisions`. The plug-in
  interface gives a module that name (`host.storeName(kind)`), and the module reaches it through
  `host.services.dataStores`, the port of the storage the instance chose (A18): a Studio with no
  access to the data stores keeps its decisions in memory with its records, and Studio never
  writes a production decision. The store is opened at the first call, so a game that never
  trades opens nothing.
- *The calls.* `update` is an `UpdateAsync` whose transform keeps no user id and no metadata (a
  decision holds no game data, N6); `remove` is `RemoveAsync`; `read` is `getFresh`, a read past
  the cache of the server (6.5). They are the calls the protocol was proved with on the bench,
  where the store of the scenarios was already a data store of the fake. A port with no
  `RemoveAsync` (services a game made itself) warns once and leaves every key for the sweep. Each
  call is counted (`transactions.decisionWrites`, `decisionRemovals`, `decisionReads`).
- *Why a data store and not a MemoryStore.* The one invariant of the marker asks that a
  `committed` decision outlive every participant that still holds the future state, and a
  participant can stay away for as long as its player does. A MemoryStore item expires after 45
  days at most, the service calls its data not durable, and it had real outages (requirements,
  section 0); a decision lost while a participant is prepared lets the next load write the abort
  over a transaction the other participant applied: one side alone, the very failure T2 forbids.
  The data store is durable, has the compare and set the decision needs, and keeps the whole
  protocol on the one service P5 already depends on. MemoryStore would save requests from the
  data store budget, which is not the limit here: what a trade costs is below.
- *What it costs.* One `UpdateAsync` (the decision) and one `RemoveAsync` per trade on the
  coordinator, plus one acknowledgement per participant resolved by another server, against
  four record writes for two players. Measured on the bench, `tradeSoup` at ten seeds: see
  [`transactions.md`](transactions.md), "Results". The writes of an experience are 300 + 20 per
  connected player a minute (requirements, section 0), and the decision and its removal take one
  each: a trade a second in an experience of 200 players takes 120 of its 4,300 writes a minute,
  beside the four record writes of the trade, which renew the leases anyway.
  The per-key limits do not bite: each decision key is written two or three times in its life.

### 11.5 Audit events (A4, I2, I5)

**Removed 04/12**, outside the library's job: this section is history. A game closes a feature
with an `allow` hook, and a two-step rollout takes the option `rolloutSwitch`.

Every operation applied produces one event, in memory, with no request:

```luau
export type OperationEvent = {
    operation: string,
    category: string?,
    record: string,
    deltas: { [string]: number }, -- total name -> difference
    uniquesIn: { string }, uniquesOut: { string },
    counterpart: string?, -- the other record of a transfer or transaction
    once: string?,
    session: string, build: string, server: string, at: number,
}
```

`createAudit(store, sink)` listens to the `applied` signal of the core and hands
events to a sink in batches, once a minute, when a batch is
full and at shutdown. Adding an event never yields and never raises; the sink runs in threads of
the module, two at a time, each with a timeout, and the buffer is bounded, so a sink that stops
answering costs events and never memory or a frame. Holes are counted on both sides: the batches
of a server are numbered and each says how many events were dropped before it, and the server
counts its dropped events and lost batches. The record, the session, the counterpart of a
transfer and the totals after the operation come with the `applied` event of the core (11.1);
the totals after are what an economy event needs as its ending balance.
A lost batch is tolerated: the audit detects, it guarantees nothing. `createAnalyticsSink` maps
events to the economy events of `AnalyticsService` (source when the totals rise, sink when they
fall), which is enough for a modest game. A large economy gives a sink that posts to its collector,
where the checks of I3 run. `meta.written` on every record is the part of I5 that needs no sink.

**The audit at shutdown** (2026-12-02). Its `beforeClose` sends what waits, but operations are still
applied after it: the steps of a trade decided while its participants release (11.4, step 3) enter
the memory each release then writes. The audit used to stop at its `beforeClose` and drop their
events without a later batch to count the hole, so the collector and the store disagreed on both
players of the trade (I2, `restartAnnouncedSlowStore` with modules, seeds 2 to 5, 18 breaches).
It now keeps them, and from the shutdown on sends what waits each time a session ends
(`host.ended`), before that session's player is gone and before `BindToClose` returns.

### 11.6 Switches (X1)

**Removed 04/12**, outside the library's job: this section is history. A game closes a feature
with an `allow` hook, and a two-step rollout takes the option `rolloutSwitch`.

**Store.** One key, `switches`, in a global store named by the naming function for the
environment: `{ [name]: boolean }`. Written by a tool, never by a game server.

**Protocol.** Each server reads it every `SWITCH_POLL_SECONDS`, with a fresh read (6.5): a cached
value would add the cache window to the delay. A read that failed is tried again after
`SWITCH_RETRY_SECONDS` (5). `switches.get(name)` is synchronous, from the last read. Base names: `shop`, `readOnly`. With transfers: `gifts`,
`trades`, `deposits`. With `rollout = "twoStep"`, one switch per slice and pair of versions, `schema.<slice>.serializer<c>.v<m>`, says which pair a save writes (30.5, 33.2); it replaced the `migration.<slice>/<name>` switches of version 8. The module hands the core `switchOn`, which answers nil while the switches cannot be read.

**Failure behaviour.** Until the first successful read, and after `SWITCH_STALE_SECONDS` without
one, every switch is closed. That age is not a timer: it is computed at each call, from the
instant the read was sent and with the larger of the two local durations (7.3), so a server that
wakes from a freeze is closed before any of its threads acts. A stored value that is not a table
counts as a failed read. An absent key means the defaults of the game's configuration. The
delay before a switch takes effect is at most the poll period plus a round trip, and the bench
measures it. `readOnly` blocks every move of value through `moveBlocked`, and so does a store that
cannot be read, unless the game says otherwise; saves continue. Every other switch is the channel
of its name for the modules, through `allow` (11.1): receipts ask for `shop`, a transfer for
`gifts` or the channel it declares, and a switch that is off, absent or unreadable refuses it.

### 11.7 Naming (N1 to N5)

> **Historical.** The manifest, `acknowledgedReset` and the `testers` override described here are removed.

One function builds the store name and the key, and one function reads them back. No other code
concatenates a name or reads a user id out of a key. Since 2026-12-02 (section 35) the game gives
the name of its store, `storeName`, and the library uses it as is: no game prefix, no data
version, no environment, no place and no test run in the name.

```luau
export type Context = {
    storeName: string, -- the name the game gives, used as is
    tester: string?, -- an isolated profile for one player (N4)
}
export type Subject = { kind: "player", userId: number } | { kind: "world", id: string }
export type Name = { store: string, key: string }

buildName: (context: Context, storeKind: string, subject: Subject?, isStudio: boolean?) -> Name
parseName: (name: Name, context: Context?) -> (Context, string, Subject?)?
```

| Part | Format | Example |
|---|---|---|
| store of players, the main kind | `<storeName>` | `PlayerData`, `PlayerData-studio` |
| store of any other kind | `<storeName>.<kind>` | `PlayerData.world`, `PlayerData.quarantine`, `PlayerData.decisions` |
| player key | `u<userId>` then `.t<tester>` when set; `u-<n>` for a Studio test player | `u1234567890`, `u1234567890.tqa` |
| world key | `w<id>` | `wplot-17` |
| manifest | the fixed store `kura.manifest`, key `manifest` | |

- **N1.** `u<userId>` is the only place a user id becomes a key, and `parseName` the only place it
  comes back. Scoped and global ids are both numbers and round-trip the same way.
- **N2.** The key never leaves the experience and nothing in a record refers to another game.
- **N3.** `resolveContext` reads `storeName` once at start: required, letters, digits,
  underscores and dashes, and short enough for its longest derived name (`<storeName>.quarantine`,
  so 39 characters) to fit the 50 characters of a data store name; a name too long is refused
  when the instance is created. The library adds no Studio suffix and refuses nothing in Studio:
  Studio safety is the game's choice, made in the name (`if RunService:IsStudio() then
  "PlayerData-studio" else "PlayerData"`). A negative user id, a test player of a local playtest,
  is accepted only when `isStudio` is true.
- **N4.** `tester` for one player comes from the option `testers` of the instance
  (`{ [userId] = { tester = "qa" } }`), so isolating a tester is a change of configuration, on a
  live server as in Studio: another profile under the same user id, in the same store. It is kept
  because neither a new `storeName` (every player) nor `freshOnJoin` (every player of a place)
  isolates one account. `nameRecord` applies the override and `locateRecord` finds the record in
  its store. Not from the switches store: a name read live could change during a session.
- **N5.** At start (`checkManifestAsync`, which `bindPlayers` calls first) the instance reads the
  key `manifest` of the fixed store `kura.manifest`: the store names the game has used, listed
  apart for Studio, the test world and live servers. A reset is a new `storeName`: a name that is
  not listed, when others are, is reported, and on a live server the start fails until
  `acknowledgedReset` names the new store name (a string). The new name is then added. Names
  written from Studio or tests never stop a live server.
- **N6.** `erasurePatterns(manifest, testers)` turns the manifest into the key patterns the game
  declares for automatic erasure: every players' store it lists, with the keys `u{UserId}` and
  `u{UserId}.t<tester>`. The record is the only key that holds one player's data, so no other
  store has a pattern.

### 11.8 Leaderboards

No module (requirement A4, decided 2026-12-01): custom leaderboards are shared data (P6), and a
game feeds its own from `applied`, which carries the totals of the slice after each operation. An
ordered store entry is derived data that the next write repairs, so it is the one place where
`SetAsync` is acceptable.

### 11.9 Tools: support, restore, erasure (X2, X4, X5)

Lune tools over Open Cloud, built on the same `readRecord`, `parseName` and transforms.

- **Support (X4).** Read and decode; leave an order in `meta.orders`. The owner applies it like an
  inbox entry. A `hold` order blocks moves of value for that record through `moveBlocked`. Built in
  33.1.
- **Restore (X2).** Refuses a record with an owner (it leaves a release request and asks to retry)
  and one with a `tx` or an outbox. Writes the data of the chosen hourly version with
  `epoch + 1`, the union of the receipts, the larger of each `sent` and `applied`, and the current
  inbox. Never restores an erased record.
- **Erasure (X5).** Writes a record with `meta.erased`, no data and `epoch + 1`, ignoring the
  lock; every later write 2 of a session answers `NotOwned` and the player is sent away. Then
  removes the key and returns the key, the date and the version removed as the proof. A new record
  under that key starts at epoch 1; sessions from before cannot match it, since a session id is
  never reused.

## 12. Plugging into the bench

The core becomes the third adapter of
[`bench/adapters/AdapterTypes.luau`](../bench/adapters/AdapterTypes.luau),
`createKuraAdapter`. It adds no behaviour.

| Adapter member | From the core |
|---|---|
| `store`, `keyOf`, `userOf` | `buildName` and `parseName` with a test context |
| `locksInKey` | true |
| `capabilities` | `transactions`, `transfers`, `schema`, `audit`, `limits`, and those of the tools once they exist |
| `readStored(value)` | `readRecord`: `data` from the slices, `holder` from the job id in `owner.sessionId`, `epoch`, `lastSession` (its revision as text) |
| `boot(server)` | `createStore({ services = services, ... })`, with ports built from the server: `getDataStore`, `spawn`, `sleep`, its clock, its job id, `BindToClose` from its globals |
| `load(userId, hooks)` | `loadAsync(userId, hooks.cancelled)`; `hooks.onSave` from `signals.saved`; `hooks.onSessionLost` from `sessionLost` and from `released("Requested")` |
| `session.isActive()` | `canMoveValue(userId)` |
| `session.save()`, `session.release()` | `saveAsync`, `releaseAsync` |
| `processReceipt` | `receipts.processAsync` |
| `transact(steps)` | `transactions.transact(steps)` |

The bench grew in four places for this (the first, second and fourth in the adapter interface), as
[`bench.md`](bench.md) foresaw. All four are made:

1. **Named operations.** The test game no longer mutates a `session.data` table, which this
   library does not have: it acts through `session.apply(operation, args)` and reads through
   `session.read()`. The operations are those of `bench/game/gameOperations.luau`; the other
   adapters apply them by mutating their table. Receipts and the steps of a transaction name an
   operation too.
2. **Transfers.** A gift and a deposit go through `Library.send` when the library has one (the
   capability `transfers`), the way `transact` is optional; a trade goes through `transact`.
3. **The fresh read.** The fake models the read cache and the refused commit that run 2 confirmed,
   and gives the read without cache behind the port (`GetAsync` with `UseCache = false`, and
   `server.getFresh`), so that polls and confirmed cancels (6.5) are exercised against a stale
   cache.
4. **Value in transit.** `readStored` returns `inTransit`, the ids waiting in the outbox, the
   inbox and the orders of a record, so a debit whose credit is still there counts as in transit
   and not as destroyed. It also returns `pending`, `migrations`, `unknown` and `corrupt`, which
   the invariants of the modules read.

The adapter also declares its `capabilities` (`transactions`, `transfers`, `schema`, `audit`,
`limits`, and those of its `tools`: `erasure`, `refunds`, `switches`, `naming`, `sweep`), takes
the build of the game in `boot(server, { build, audit })`, and returns the reason of a refused
load. `createKuraAdapter` maps them as follows:

| Adapter member | From the core |
|---|---|
| `session.read()`, `session.apply(operation, args)` | `read`, and `apply` of the operation registered under that name |
| `load` second result | the `reason` of a refused load (`NewerData`, `MigrationFailed`, `Corrupt`) |
| `send(session, target, transfer, args)` | `inbox.send`, true once the `Pending` is past its refusals |
| `boot` options | `build.migrations`, `build.brokenValidate` and `build.dataVersion` into the slice declaration and the naming context; `audit` as the sink of `createAudit` |
| `tools` | `tools/erase`, the support order of a refund, the switches store, the tester override, `tools/sweepOutbox` and `tools/sweepTransactions` |
| `world` | the store of the world records and `readRecord` on them |

Mapped so far:

- `read`, `apply`, and the reason of a refused load;
- of the `boot` options, the migrations and the validation of the build (capability `schema`);
- `processReceipt` through `receipts.processAsync`;
- `send` through `inbox.send` (capability `transfers`): the gifts and the chest deposits of the
  test game, each transfer of `gameTransfers` declared on the inbox with the operations that carry
  its debit and its credit (`createCoreSend`);
- `inTransit` in `readStored`, from the outbox, the inbox and the parked entries of the record
  (`readCoreTransit`);
- `world`, for reading only: the store of the world records of the core and `readCoreWorld` on
  them. No server of the test game holds a chest, so a deposit stays in the inbox of its chest,
  in transit, and the chest itself is never credited.

Still unmapped:

- `transact` (capability `transactions`, 11.4, not built): a trade of the test game is still four
  changes made by hand, so T1 on a trade and I1 on its item stay the game's exposure;
- the `audit` option of `boot` (capability `audit`, `createAudit` as its sink);
- `tools` (erasure, refunds, switches, the tester override, the sweeps);
- `limits` (capability `limits`): the size limit per record and the rate limit per player behind
  `allow` (E6), not built;
- `pending` in `readStored` (with the transactions), and `build.dataVersion` into the naming
  context.

## 13. Failure analysis

For each step: what a crash, a freeze, an unknown outcome or an outage leaves behind, and why that
is safe. "Crash" is a server that stops where it stands; "freeze" one that stops and resumes with
its threads in any order.

### 13.1 Load

| Step | Failure | What is left | Why it is safe |
|---|---|---|---|
| write 1, record free | crash before it lands | nothing | |
| | crash after it lands | a lock with no server behind it | `renewCount` never moves; the next load takes it after 35 s, less the age credit |
| | landed, call raised | a lock this load does not know it has | the retry carries the same session id and finds itself owner. It adopts the record with no lease, and earns one with its first `Saved` write, so a taker that started counting at the first attempt cannot overlap it |
| | outage | nothing; retries until `LOAD_TIMEOUT_SECONDS` | the player is sent away; nothing was written (E5) |
| write 1, request | landed or not, crash of the taker | a request in the key | the holder releases at its next renewal; the record is then free for whoever comes. A request that outlives its target is ignored and removed |
| waiting | taker freezes | nothing new | on resume it has waited longer, not less; the takeover is still conditional on the unchanged owner |
| write 1, takeover | holder renews just before | the transform sees another `renewCount` | cancelled; the observation starts again |
| | holder's renewal in flight lands after | cancelled by the epoch | the holder gets `NotOwned`, and its lease was never extended by that call |
| | holder frozen, resumes after | its `canMoveValue` is false at once (its lease ended 10 s before the takeover) | no value leaves; its first save says `NotOwned` |
| | clocks skewed between servers | nothing compares them | `clockSkew` |
| `prepareLoad` refuses | | nothing written, no lock | the record is as it was (I4) |
| `resolveOnLoad` fails | | a lock | released at once with zones untouched; or, after a crash, taken later |
| the player left during the load | | a lock just acquired | released at once |

### 13.2 Held

| Step | Failure | What is left | Why it is safe |
|---|---|---|---|
| between saves | crash | the last `Saved` state and a lock | at most `RENEW_PERIOD_SECONDS` of this player's own progress is lost. No transfer is half done, because none leaves before its save (T1) |
| | freeze | memory ahead of the key | on resume, the clock stops value moving before any thread acts. If the record was taken, everything since the last save is dropped by `NotOwned` |
| write 2 | landed, call raised (`Unknown`) | the key ahead of what the server believes | value cannot move; the next transform sees its own `lastSession` and resolves `Saved` |
| | did not land (`Failed` or `Unknown`) | the key behind | value cannot move; retried from 1 s; resolved `Failed` once a later write commits |
| | no answer for 20 s | a call that may still land | counted `Unknown`; if it lands late, it is this session's older complete state, and a later save's revision check or the changed key stops it from overwriting newer data |
| | outage, minutes or an hour | sessions `Held`, value cannot move, nobody kicked | 7.8 |
| | the experience budget is empty | `Unknown` until measured (E1) | every write that can wait pauses 20 to 30 s, the retry too; releases and receipts are never held back (23.4) |
| write 2 reads a request | | an ordinary save, the request still in the key | the holder stops value moving when the reply is handled, then releases. Until then it is the owner in the key, so the value it lets move is rightfully its own. A crash in between leaves a lock that is taken after the wait |
| write 2 sees another owner | | nothing written | confirmed on a fresh read, then `sessionLost`. The former holder never writes again |
| a transform is given a cached value | | a commit is refused and the transform runs again; a cancel that ends something is checked on a fresh read (6.5) | no decision that ends or takes a session rests on a cached value |
| stolen, released by the taker, then the old holder saves | | owner absent | an absent lock is not its own: `NotOwned` (`stolenReleasedThenOldWrites`) |

### 13.3 Release, rejoin, shutdown

| Step | Failure | What is left | Why it is safe |
|---|---|---|---|
| release | crash before it lands | a lock, the last `Saved` state | taken after the wait |
| | landed, call raised | a released record, a server unsure | the retry sees no owner and its own `lastSession`: `Saved` (`releaseWrittenButErrored`). If another server acquired and saved in between, the outcome stays `Unknown`; the data is in the key either way |
| | cannot land for 25 s | a lock | abandoned; the lease ends by itself, a taker waits 35 s |
| quick return, release in flight | | | the load waits for the release of this server instead of asking the key |
| quick return, old visit not ended | | | the load releases the old session; the old handler's release finds an ended session and does nothing |
| shutdown | slow service | releases in flight at 25 s | what did not land stays locked with its last `Saved` state, at most one period old |
| | a save queued behind | | it became the release |

### 13.4 Modules

The tables of 11.3 and 11.4 cover transfers and transactions step by step. For receipts:

| Step | Failure | What is left | Why it is safe |
|---|---|---|---|
| grant in memory, before the save | crash | nothing | the platform asks again |
| save `Unknown`, had landed | | receipt and grant in the key, answer `NotProcessedYet` | the replay finds the id in the saved state: `PurchaseGranted`, no second grant (`receiptReplay`) |
| save cannot land | | grant in memory only | `NotProcessedYet` every time (`receiptGrantImpossible`); gone with the session if it is lost |
| answer lost by the platform | | receipt in the key | the replay answers from the key |
| shutdown during the purchase | | the release carries the grant, or not | acknowledged only if a `Saved` was seen; else replayed |

## 14. Requirement map

Every scenario named here is in the bench ([`bench.md`](bench.md#the-scenarios)), with the
invariant that judges it; those that need a module only run on a library that has it. "Spec" is a
Lune spec next to the file, where a scenario would prove nothing more.

| Id | Kept by | Proved by |
|---|---|---|
| A1 | `read`, `update`, `apply`, `applyAll` on memory; snapshot at send in `saveSession` | spec; `ordinaryActionSpam` (zero requests) |
| A2 | `slice`, `inferValidator`, `fillFromDefault`, `saveTransform` keeping unknown slices | spec |
| A3 | `runOperation`, `classifyFlow`, `canMoveValue`; `update` refusing a lowered total in Studio and tests | spec; `frozenServer` (P2 count) |
| A4 | `operation`, `runOperation`, audit events | spec; `conservationAudit` |
| A5 | `signals`, `onChanged`, `observe`; a write that returns its argument changes nothing (20.5) | spec; spec `values` |
| A6 | `Result`, `Pending`; a transaction's `Pending` settled from `meta.resolved` of the participants | spec; TLC `ReportMatchesKeys` |
| A7 | `Slice<T>`, `Operation<A, R>` | strict analysis of the examples and of the bench adapter |
| A8 | `ServiceTypes`, `testing/` | the bench itself runs the core in Lune; spec for `failNext` |
| A16 | `Slice<T>` carrying the calls that take a function of its data (`createSliceHandle`), `Operation<A, R>` with a required `sample` (`carryTypes`), unknown options refused (`findUnknownField`) | `lune run completion` (`bench/completion`), both solvers; spec `createSliceHandle` |
| P1 | `saveTransform` (epoch, absent lock), `acquireTransform`, no `SetAsync` | invariant P1 in every scenario; `stolenReleasedThenOldWrites` |
| P2 | `canMoveValue`, `elapsedSince`, value stopped after `Failed` or `Unknown`, while `Releasing` and on an adopted acquisition; TLC `LeaseImpliesHolder`, `NoStaleExit` | `frozenServer`, `frozenServerBuffered`, `serverLosesDataStore`, `repeatedSaveFailures`; `failedSaveThenTransfer` |
| P3 | `takeoverDue`, the conditional takeover of `acquireTransform` | `clockSkew`, `serverLosesDataStore`, `lostReleaseMessage`; `renewalFailing` |
| P4 | release request reported by write 2, then value stopped and release in one write; `createSessions` by key, `loadSession`; TLC `EventuallyLoads` | `changeOfServer`, `rapidRejoinSameServer`, `rejoinOldPlayerReferenced`, `releaseWrittenButErrored`, `unnoticedDeparture`; `gameUpdate` |
| P5 | `Held` with value unable to move and no kick, `nextBackoff`, no dead-by-age rule | `dataStoreOutage5Min`, `dataStoreOutage1Hour`, `serverLosesDataStore` |
| P6 | the session mode isolated in `core/session` behind `createSessions` | every scenario run again per mode (none to add in version 1) |
| E1 | `classifyError`, `resolveUnknown`, `lastSession` | invariant E1; `releaseWrittenButErrored`, `repeatedSaveFailures` |
| E2 | complete states, revision check (TLC `DataNeverRegresses`); `once`; per-pair `seq` sent strictly in order | `repeatedSaveFailures`, `receiptReplay`; `lateRedelivery` |
| E3 | `scheduleSaves`, `createBudget`, `saveClass`, `classifyThrottle` (23.4) | `massDepartures`, `matchEnd`, `repeatedSaveFailures`, `serverCrash`, `reserveKept50`, `reserveKept100`; `scheduleSaves.spec` |
| E4 | `closeSessions`, `createLane` | `shutdownFiftyPlayers`, `shutdownDuringPurchase` |
| E5 | write 1 never writes data; `prepareLoad` refuses | invariant E5; `dataStoreOutage5Min`; `failedRead` |
| E6 | `forcedSaveRefused` for `saveAsync`, the classes of the budget (23.4); the per-player limit of transfers is the `rateLimit` plug-in | `ordinaryActionSpam`, `tradeSpam`; `scheduleSaves.spec` |
| E7 | `checkSlice`, `isStorable`, `measureBytes`; `recordRefusal`, `recordBytes`, `watchRecordSize` for the whole record (23.5) | `unboundedList`, `refusedString`; `recordSize.spec`, `depthAtEveryEdit.spec` |
| T1 | inbox module, steps 1 and 2 | `giftThenCrash`, `serverCrash` (through `send`, now that the bench has transfers) |
| T2 | transactions module: `meta.resolved`, prepare refused once resolved, report from the participants; TLC `AllOrNothing`, `MarkerOutlivesPending`, `ReportMatchesKeys` | `transactionInterleaved`; `sameItemTwoTrades` |
| T3 | inbox module, steps 3 to 5, deposits strictly in sequence by owner and sweeper; quotas; TLC `AtMostOnce`, `Conservation` | `replayedDelivery`, `floodedInbox`; `giftThenCrash` |
| T4 | inbox to a world record; short sessions | `soup`, `serverCrash` (chest deposits, invariant T4) |
| T5 | receipts module | `receiptReplay`, `receiptGrantImpossible`, `shutdownDuringPurchase`; spec: seeded stories of the module (`runReceiptStory`) |
| T6 | support orders; `TX_ABORT_SECONDS`, `sweepTransactionsAsync` | `refund`, `orphanTransaction` |
| I1 | `uniques` of a slice; transfers and transactions as the only way out | invariant I1 in every scenario |
| I2 | audit module | spec: the sum of the batches is the ledger, and a lost batch is a known hole; `conservationAudit` |
| I3 | the sink's collector, outside the game servers | `valueCreatingBug` |
| I4 | `prepareLoad`, quarantine, `createBreaker` | `corruptSlice`, `validateBrokenForAll` |
| I5 | `stampWritten`, audit events | exercise, not a scenario |
| S1 | one record, `data` by slice key, unknown slices kept | spec; `unknownSliceKept` |
| S2 | `prepareLoad`, `runMigrations` on a copy | `failingMigration` |
| S3 | `meta.migrations` checked in write 1; pending migrations with `down` | `rollbackAfterPartialMigration`, `placesPublishedApart`, `twoStepRollout` |
| S4 | plain JSON by default; serializers are pure Luau; the compact serializer is opt-in and versioned | spec: round trip of each serializer, corrupt compact buffers refused |
| X1 | switches module | spec: closed until read and when stale, effect delay measured; `switchOffDuringTrade` |
| X2 | `tools/restore` | exercise; spec of the merge |
| X3 | `report.count`, the heartbeat of the game | the real-server trial |
| X4 | `meta.orders`, tools | exercise; spec of the order merge |
| X5 | `meta.erased`, `tools/erase` | `erasureWhileConnected` |
| X6 | nothing in version 1 | decision reviewed at release |
| N1 | `buildName`, `parseName` | spec: round trip, global and scoped ids |
| N2 | nothing of value outside the record; no id shared between games | `scopedIdPlayer` |
| N3 | `resolveContext`, `buildName` | spec: table of contexts, Studio refused on production |
| N4 | overrides in the switches store | `isolatedTester` |
| N5 | the manifest and `acknowledgedReset` | `nameVersionChanged` |
| C1, C2, C4 | `ControlFormat`, `resolveOptions` (18.1) | to add: spec of every option at every scope, forced checks in Studio and test modes |
| C3 | the mode component; `unlocked` (18.2, removed 03/12, owner) | to add: spec of the refusals of `unlocked`; the core's scenarios per mode |
| A10 | `deepFreeze` everywhere, `writes`, `copyWithOrigins`, `restoreByOrigin`, `perItem`, incremental `checkSlice` (19) | bench: frozen and unfrozen summaries identical (mission 17); specs `values`, `restoreByOrigin`, `perItem` (random edits), `checkSlice` (property); `lune run devchecks` |
| A11 | double run, `replayLog` (20.1, 20.2) | specs `doubleRun` (clock, random, captured counter, outside table) and `replay` (outside state, buffer written in place, total kept outside, bound); the sweep runs both, forced in the test world |
| A12 | `callGame`, `noYield` (20.3) | specs `callGame` and `yields` (each kind of game function); `lune run devchecks` for its cost |
| A13 | one `Result`, the `Reason` union, `safeCall` (21) | to add: analysis of the matching fixture under both solvers; traceback spec |
| E8 | `restartSessions`, the `restartScheduled` port (23.6) | spec `restartSessions`; `restartAnnounced`, `restartAnnouncedSlowStore`, invariant E8 (`checkRestart`); `serverCrash` for a close with no `BindToClose` |
| E9 | `teleportAsync` (23.1), `bindPlayers` for `TeleportInitFailed` | specs `teleportSession`, `teleportEdges`, `bindPlayers`, `quickRejoin`; `teleportSaved`, `teleportSaveFailed`, `teleportSaveUnknown`, `teleportInitFailed`, `quickRejoinEveryStep` |
| E10 | stored form reused at renewal (23.2) | to add: spec of zero serializer calls; `fullServerRenewals` |
| E11 | `playerText` module (25) | to add: case `filterAbsentAuthor`; module specs |
| E12 | `createGate` through `tasks.spawn`, `closeSessions` (23.3) | to add: spec on the fake engine; the core suite without `runApart` |
| I6 | `validateSerialized`, `isStorable` after decode, `validateEveryWrite` (22) | to add: specs of corrupt stored forms; case `invalidUtf8` |
| S5 | `Migration.validate`, `runMigrations` (24.1) | to add: spec of the failing step; `failingMigration` |
| S6 | `RecordMigration` in `prepareLoad` (24.2) | to add: rename, merge, split specs; `sliceRenamedDuringRollout` |

## 15. Deviations and additions

Each is a proposal to carry into `requirements.md`.

**Deviations.**

1. **Transactions only among records the coordinator holds (T2).** The requirement does not limit
   them. Writing a prepared state into a record another server holds needs that server's
   cooperation and a second protocol; the inbox already carries value across servers. The zone is
   in the format so the limit can be lifted.
2. **Reservation by slice, not by item (T2, "items are reserved").** A transaction reserves the
   slices its steps touch, for the three round trips it lasts. Simpler to prove; coarser for the
   player, whose inventory is busy for about a second.
3. **No unattended sweeper for outbox entries (T3).** Entries are delivered by the source's owner,
   at the source's next load, or by a tool given keys. A transfer whose source server crashed
   waits for one of the three. Finding such records without a list costs an index write per
   transfer; the bench should measure how long entries wait before that is paid for.
4. **A plain update that lowers a total is applied in production (A3).** The requirement refuses
   it in Studio and tests and is silent on production. Refusing there would turn a missed test
   into a broken game; it is counted and reported instead.
5. **A load gives up (P5 against the baseline).** After `LOAD_TIMEOUT_SECONDS` the arriving player
   is sent away with a message. P5's "no kick" is kept for players already in a session.
6. **`SetAsync` on leaderboard entries (P1 says never).** Only for derived data outside records.
7. **Relative requires.** The owner's convention is an absolute alias; a library that loads in
   Lune and under any mount cannot use one.

**Additions.**

8. **The epoch lives in `meta.owner`, which is always present**, with `sessionId` absent when the
   record is free. One place for the epoch, and it survives a release, which is what "never goes
   down" needs.
9. **Renewal and periodic save are one write.** One period, one budget, and the most a crash loses
   equals the renewal period.
10. **A second local clock for the lease** (`elapsedSince`): the larger of two local durations for
    the holder, the smaller for the taker. Guards against one clock stopping during a freeze.
11. **Age credit from `UpdatedTime` (P3).** It compares two stamps of the service with each other,
    never with a server's clock. P3's wording ("on the taker's own clock") should mention it. Off
    until verified.
12. **The release request names its target session and epoch.** From KeepBlox.
13. **The revision check in write 2**, against a duplicate that lands late.
14. **`Failed` is defined as "cannot have landed"**, from a table of error codes; all else is
    `Unknown`.
15. **Slice fields `uniques` and `maxBytes`**, which I1 and E7 need and A2 does not list; and
    `down` on a migration, which the two steps of S3 need.
16. **`applyAll`, `canMoveValue`, `canMoveValueChanged`, `saveResolved`, `loadAsync` and
    `releaseAsync`** in the API (9.2).
17. **`parked` deliveries**, so a credit that cannot be applied blocks nothing and loses nothing.
18. **Local delivery** of a transfer to a record the same server holds, which saves a write and
    keeps the same guarantees.
19. **Dropped items stay in the dropper's record** until picked up (T1), instead of a record for
    the ground.
20. **Short sessions** for records no server holds for long (T4), and for the transaction sweeper.
21. **The naming manifest and the acknowledged reset (N5).**
22. **A tombstone before the removal (X5)**, so a session connected during the erasure is fenced
    by a record and not only by an absence. Geode keeps such a marker in the key.
23. **Four changes to the bench** (section 12): three to the adapter interface, and the read
    without cache behind the port.
24. **A platform constraint to add to section 0 of the requirements**: `UpdateAsync` may give its
    transform a value cached for a few seconds, and refuses a commit computed from it (run 2, Q8,
    atomic in 3 of 3 rounds). With it, the rules of 6.5: fresh reads for polls and before a
    session is ended, a lost write kept visible, the parameter `CACHE_WINDOW_SECONDS`, and
    `FRESH_READ_BEFORE_WRITE` as an option that is off.

**Changes that model checking forced** (section 17). The first two change what P4 and P2 say in
the requirements; the others make T2 and T3 exact.

25. **A release request is reported by the transform, not obeyed by it (P4).** The holder stops
    value moving, then saves and releases in one write. P4's "the holder saves and releases in one
    write" stays true; the write that reads the request is no longer that write.
26. **No lease on an adopted acquisition (P2)**, until the first `Saved`.
27. **`meta.resolved`**, a bounded record per key of the outcome of its transactions, and a
    prepare refused for an id that is in it (T2).
28. **A transaction's result is reported from the participants, never from the decision key**
    (T2, A6), with `unresolved` when they cannot say yet.
29. **Deposits strictly in sequence**, each only after every earlier one of the pair is confirmed,
    for the owner and the sweeper alike (T3).

**Changes made while implementing version 1 of the core** (`src/`, session mode).

30. **An unknown save is resolved `Saved` only by its own revision in the key** (8.2). A later
    revision of the same session settles it as unknown for good. The first draft of the table
    said "at or above", and the bench reported it under E1 (`repeatedSaveFailures`).
31. **The load loop reads first** (7.5). Each turn is a fresh read, the transform of write 1
    evaluated on it, and a call of write 1 only when that evaluation writes something. One read
    more than "call write 1 first" for a free record; in exchange every answer that ends a load
    or adopts a record comes from a fresh read, with one code path.
32. **A cancel of write 2 that the fresh read contradicts counts as `Failed`** and is tried again
    after the back-off (6.5, rule 1). This covers the row "a confirmed write is gone", which is
    only believed on a fresh read.
33. **The periodic save is one timer per session, armed again after every save**, whoever asked
    for it, so a save the game asked for and that failed is retried after one second and not at
    the next period (7.4).
34. **Bounds that are no safety rule count on `os.clock` alone**: the load timeout, the give-up of
    a release, the budget of a shutdown. The larger of two local durations stays for the lease and
    the smaller for the taker's wait (7.3, 7.5).
35. **`once` is declared with the operation and handed to the listeners of `applied`**, with the
    measured deltas. The core keeps no list of ids across saves: that is the zone of the module
    that needs it (receipts, inbox), so the core alone answers no `Duplicate`.
36. **Migrations listed for a slice this build does not declare are ignored** at load, since that
    slice is not touched; and a slice the record never had lists its migrations at the first
    save, because it starts in the newest shape (10).
37. **A migration applies at once, with or without a `down`**: the two-step activation of S3
    needs the switches module.
38. **Names of files.** `declareSlice` and `declareOperation` for `slice` and `operation`;
    `acquireRecord` is the load loop and `loadSession` what surrounds it (7.6); `nameRecord` is
    the one place an id becomes a name; `createSession`, `startRelease`, `endSession`,
    `announceCanMoveValue`, `collectSlices`, `readFresh`, `commitSlice` and `createSignals` are pieces
    the layout of section 2 did not name. `testing/createMemoryWorld` gives several servers over
    one set of stores and one clock, with `stop`, `freeze` and `failNext`.
39. **Two options and one port**: `freezeValues` (on everywhere by default since `values.md`
    measured it) and `strictUpdates` (on in Studio by default) in the configuration,
    and `report.fail` for an error caught in a listener.
40. **`createRobloxServices` takes the engine as an argument**, `{ game, task, Instance, warn }`,
    instead of naming Roblox globals (section 9.3 calls it with none). The repository is analysed
    on the standard platform, which knows no Roblox global, and the library must load in Lune.
    Its spec runs it on a fake engine. It has not run in Roblox. Changed on 2026-12-02 (3.1): the
    library finds the engine itself, and a spec passes a fake one in `options.engine`.
41. **Not built yet**: the manifest check at start (N5; its transform exists), `createBreaker`
    and the quarantine copy (I4), `createTokenBucket` (E6), the age credit of 7.5 (off by design). The Studio warning above a few
    writes per second (A5) is built: `warnFastWrites`, `ControlFormat.FAST_WRITES`.

**Changes made while giving the core its plug-in interface** (11.1), with the modules moved onto
it. None changes a guarantee of the requirements.

42. **The plug-in types live in `KuraTypes.luau`**, not in a `core/store/PluginTypes.luau`:
    the instance carries its host (`Kura.internal.hostOf`), so the two files would require each
    other. `src/modules/PluginTypes.luau` and the `Host` of `InboxTypes` are gone.
43. **No `snapshot` hook.** The first draft of the interface asked each plug-in for a copy of its
    zone at every save. The zones of a session now live in the core's memory (`zone`, `setZone`)
    and are replaced as a whole, so the core takes the snapshot itself, for nothing, with the
    one of the slices. Receipts keep their purchase ids there, as the inbox keeps its entries.
44. **`merge` and `afterSave` are given the snapshot of the save** (`SaveContext.memory`), and
    `afterSave` runs once the session is out of the tables when the save ended it.
45. **A session holds its record during `resolveOnLoad`**: it is `Held`, its lease is renewed and
    the handle works, while the game still reads nothing (`loaded` comes after). A plug-in that
    refuses the load gets the record given back by the ordinary release, which writes the
    coherent state memory holds; the load answers `Unresolved`.
46. **`allow(session, channel)`**, a seventh hook: the switches module answers it with the switch
    of the channel's name, and receipts (`shop`) and transfers (`gifts`, or what the transfer
    declares) ask it. The per-player rate limit of E6 will answer through the same hook.
47. **`host.apply` by name never raises** (`UnknownOperation`, `Raised`), and tells the listeners
    of `applied` the counterpart. `apply` of the public API still raises on a name that is not
    declared: there it is a defect of the game.
48. **A record has a name between records, `"<kind>/<key>"`** (`recordName`, `locateRecord`):
    what a transfer writes as its source and its target and what an audit event names. It holds
    no store name, so it reads the same in every environment.
49. **Not built yet on that interface**: the rate limit of E6 behind `allow`, the announcement
    of a move a plug-in blocks at the instant it blocks it (it comes with the next save), the
    two-step activation of migrations (10) that needs the switches, and the transactions (11.4).

## 16. To settle on the bench and on the real service

- Every value of section 5, by sweeps: the stale-serving window must be zero in every scenario,
  and the takeover of a dead holder, the loss on a crash and the load time must beat
  [`bench-baseline.md`](bench-baseline.md).
- Settled by run 2 on the real service (Q8, `staleCacheCommit`, atomic in 3 of 3 rounds): a commit
  computed from a cached read is refused and the transform runs again. `FRESH_READ_BEFORE_WRITE`
  is off. The conformance suite keeps the measurement, so a change of the service would show.
- Measured by the first run on the real service, and folded in above: a transform can be given a
  cached value; a cancelled `UpdateAsync` draws no budget, a commit draws one `UpdateAsync` and
  one write; a rerun costs nothing more; `Version` changes at every write while
  `ListVersionsAsync` keeps one per hour; a transform that returns the value alone clears user ids
  and metadata; an empty server starts with 120 requests of each type. Not confirmed: the limit
  of 4 MB a minute per key. Not measured: the experience budget, messaging after a freeze.
- Measured by the first run of the core on real servers (`docs/bench.md`, "First results of the
  core suite"), with the production timings of section 5 and the ports of
  `createRobloxServices`: a takeover of a cut holder at 35.6 s for a bound of 35 s, value
  stopped moving on it by itself 8.4 s after the cut and its stale save refused; a release on request
  landing 0.25 s after value stopped moving, the taker loaded in 11.4 s (bound 24 s); a handoff gap of
  1.2 to 1.6 s; value unable to move on an adopted record for 4.75 s until its confirming save; no
  two owners and no write by a non-owner. Settled there too: three tasks run on three servers
  with real job ids, store names with dots are accepted, and the end of a Luau execution task
  shuts its server down, which runs `BindToClose` (a held record was released 0.4 s later).
- Still to measure on the real service: whether `BindToClose` waits its full 30 s when
  `closeSessions` waited on a session. A gate wakes its waiters with `coroutine.resume` from the
  thread that opens it, so the callback returns on the thread of the last session to end, and
  the engine may not see it return (a Luau execution task whose script ended that way ran until
  its timeout). Nothing is lost either way: every release is over before `CLOSE_BUDGET_SECONDS`;
  only the end of the shutdown may come later than it needs to. Whether `UpdatedTime` of successive writes of one key
  never goes back (before the age credit is turned on); the exact length of the cache window, and
  whether this server's own writes refresh it; which local clocks advance across a real freeze.
- Each broken variant of [`spec/README.md`](../spec/README.md) should exist as a mutation that a
  bench scenario catches. That is the link between the model and the code.
- Added by requirements version 7: where `JSONEncode` switches between `base64` and `zbase64`
  (the rule `encodeBufferJson` emulates must match every size of run gh-46513061746-1); what the
  engine does with each kind of invalid UTF-8 (case `invalidUtf8`); `FilterStringAsync` with an
  absent author (case `filterAbsentAuthor`); whether a `BindToClose` callback returning inside a
  `coroutine.resume` holds the server for 30 s, before the fix of 23.3; the write budget of a
  renewal every 10 s at the scale of a full server (23.2); whether `TeleportService` works in a
  Studio multiplayer test; the cost of `callGame` per call (20.3) and of a copy-mode operation on
  the game's real slices (19.2).

## 17. Model checking

The session handover and the transfers are specified in TLA+ and checked with TLC. The
specifications, the traces of every hole and how to run them are in
[`spec/README.md`](../spec/README.md). A model proves the protocol as written there, on small
sizes; it proves nothing about the Luau code.

| Model | Size | Result | Distinct states |
|---|---|---|---|
| `Session.cfg` | 2 servers, 1 owned write per session, epoch up to 2 | pass | 552,070 |
| `Session_late.cfg` | 2 servers, late writes, 2 owned writes per session | pass | 37,638,888 |
| `Session_large.cfg` | 3 servers, 1 owned write per session | pass | 73,412,216 |
| `Session_live.cfg` | 2 servers, at most 2 faults, fairness, `EventuallyLoads` | pass | 383,959 |
| `Session_altfix.cfg` | as `Session.cfg`, with the alternative fix of 6.2 | pass | 475,306 |
| `Session_teleport.cfg` | 2 servers, 2 owned writes per session, a holder may teleport (23.1) | pass | 2,434,474 |
| `Session_teleport_late.cfg` | the same with late writes | pass | 58,931,129 |
| `Transfer.cfg` | 1 gift, 1 transaction, 2 copies of a message in flight | pass | 12,060,334 |
| `Transfer_gifts.cfg` | 3 gifts, 2 copies in flight | pass | 1,948 |
| `Transfer_large.cfg` | 2 transactions, 1 copy in flight | pass | 29,768,450 |

**What it changed in this design.** Six holes, each kept as a variant in `spec/broken/` that TLC
must fail:

| Hole | Variant | Fix, and where |
|---|---|---|
| a renewal that releases by itself leaves value free to move on the former holder | `Session_ReleaseInRenewal` | the transform reports the request; value stops moving, then the release (6.2, 7.2) |
| a lease on an adopted acquisition outlives the taker's wait | `Session_AdoptWithLease` | no lease until the first `Saved` (6.1, 7.3) |
| the coordinator reports from the decision key | `Transfer_ReportFromMarker` | report from the participants (11.4, steps 3 and 4) |
| a late prepare after the outcome applies twice | `Transfer_PrepareIgnoresOutcome` | `meta.resolved`, prepare refused (11.4, step 1) |
| a deposit ahead of an earlier one loses it | `Transfer_DepositOutOfOrder` | deposits strictly in sequence (11.3, step 3) |
| a late write 1 locks a released record for a session already over (found by the bench first, `soupSwarm` seed 6) | `Session_LateClaimTakes` | write 1 takes the record only in the epoch of its read (6.1) |

**What it confirmed.** Three rules the design already had are each needed, in the sense that the
model fails without them:

- the **revision check** of write 2: without it a late copy of an old save puts older data back,
  and a late renewal puts `renewCount` back to a value a taker already observed
  (`Session_NoRevisionGuard`);
- the **epoch check**, and not the owner alone (`Session_NoEpochCheck`), with the absent lock that
  is nobody's (`Session_AbsentLockIsOurs`);
- a **local clock that keeps counting through a freeze** (`Session_FrozenClockStops`), which is
  why `elapsedSince` takes the larger of two local durations for the holder and the smaller for
  the taker.

It also confirmed the two readings of the clock (the lease from before the send, the taker's wait
from the reply), the margin condition `(lease + margin) / (lease - margin) >= fastest / slowest
clock`, which the 35 s against 25 s of section 5 meet up to a ratio of 1.4, the abort written
before a lock is lifted, and the marker that outlives every prepared participant.

**The teleport (23.1).** A release that can be cancelled changes the steps of the protocol, so the
model has it since version 7: one try to save and release, cancelled when the call is known not to
have left, and resolved by ordinary saves when its outcome is unknown. Both teleport models pass
every invariant, the five older models keep their state counts with teleports off, and the
variant that cancels on an unknown outcome and keeps serving (`Session_TeleportCancelBlind`)
fails. The same mutation in the Luau code is caught by the bench: `teleportSaveUnknown` breaches
P4 in 4 seeds of 12 and E1 in 3.

**What it does not cover.** The data and its migrations, the load timeout, giving up a release,
shutdown, quotas, parked entries, the sweepers, budgets, and the age credit of 7.5, which
therefore stays off until it is modelled or measured. The `lastOutcome` guard of `canMoveValue` is
kept although the session model does not need it (7.3).

## 18. Control

The principle is stated in [`requirements.md`](requirements.md#control) (C1 to C4). Here is how
the code keeps it.

### 18.1 Options and their scopes

`createStore(options)` takes the instance's options; `slice(definition)` takes the same
names where a slice may override them; `operation(definition)` takes `writes` alone. Each option
name is declared once, with its scopes and its default, in `ControlFormat.luau`:

```luau
-- ControlFormat.luau (extract)
local OPTIONS = {
    freezeValues = { scopes = { "instance", "slice" }, default = true, development = "forced" },
    writes = { scopes = { "instance", "slice", "operation" }, default = "copy", development = "asSet" },
    replayCheck = { scopes = { "instance", "slice" }, default = false, development = "forced" },
    doubleRun = { scopes = { "instance", "slice" }, default = false, development = "forced" },
    detectYields = { scopes = { "instance" }, default = true, development = "forced" },
    validateEveryWrite = { scopes = { "instance", "slice" }, default = false, development = "forced" },
    -- maxBytes, refuseBuffers, serializer, compact, naming, timings, retries, modules, services
}
```

`resolveOptions(instance, slice, operation, environment)` gives the setting in force, and is the
only reader of options. It refuses an unknown name with the list of known ones (C2). The
environment is `"studio"`, `"test"` (the memory world) or `"live"`; in the first two a `"forced"`
check stays on, and turning it off warns once per name (C4). The table of tunables in the
requirements is the documentation of this file; a spec compares the two lists.
**As built** (`src/core/control/`). `ControlFormat.OPTIONS` holds the options this build takes,
each with its `scopes`, its `kind` (`boolean`, `number`, `mode`, `writes`), its `default` and its
`development` rule: `mode`, `freshReadBeforeWrite`, `freezeValues` (instance and slice, forced),
`writes` (instance, slice and operation), `doubleRun`, `replayCheck` and `validateEveryWrite`
(instance and slice, forced), `detectYields` and `strictUpdates` (forced), `maxBytes` and
`refuseBuffers` (instance and slice) and `debug`. `ControlFormat.ROWS` says, for every row of the
requirements' table, whether it is options of this file or something set elsewhere (a field of a
declaration, `SessionFormat`, an argument), and
`ControlFormat.spec` compares rows, order, scopes, defaults and the forced column with
`docs/requirements.md`. `ControlFormat.FIELDS` lists what a declaration may hold besides options.

- `checkNames(scope, declaration, label)` refuses, at `createStore`, `slice` and
  `operation`, any name that is neither a field nor an option of that scope, with the names the
  scope knows: a typo and an option set where it means nothing raise at once (C2).
- `readEnvironment(server)` gives `"studio"` (`isStudio`), `"test"` (`server.testWorld`, set by
  the memory world of `testing/` and by every bench server) or `"live"`.
- `resolveOptions(instance, slice, environment, warned, warn)` is the only reader: the slice's
  value where the option takes the slice scope, else the instance's, else the default; a value of
  the wrong kind raises. In Studio and tests a forced check is on whatever was set, and setting it
  off warns once per name and instance. The instance keeps the result as `context.settings`, a
  slice resolves its own (`maxBytes`) when it is declared.

### 18.2 Modes

A record kind declares its mode: `session` (version 1), `unlocked`, later `native` (P6). The mode
is the component that builds write 1 and write 2 (section 6) and decides `canMoveValue`.

- **`session`** is sections 6 to 8.
- **`unlocked`** (removed 03/12, owner: the option `mode` is gone, every instance is `session`)
  has no owner, no epoch and no lease: write 1 reads and writes nothing, write 2
  writes the slices this server changed and keeps every other slice as the key holds it, so the
  last write wins per slice, among the servers that changed it. `canMoveValue` is always false, so
  any operation that lowers a total is refused; `declareSlice` refuses a slice with `totals` or
  `uniques` in an `unlocked` kind, the modules of receipts, inbox and transactions refuse to
  attach to it, and it never takes nor writes a record of the `session` mode. It suits settings
  and preferences, where losing a change is acceptable and no value can be duplicated: a change
  is lost to another server's change of the same slice up to one renewal period after a hop, and
  the changes of a crashed server since its last save.
- **`native`** wraps Roblox's lock once it ships (requirements, section 11).

No option turns one rule of a mode off (the epoch check, the lease, the release in one write).
A developer who wants fewer guarantees for some data picks another mode for that kind of record.

**As built** (removed 03/12, owner: `mode`, `modeTransforms`, `acquireUnlocked`, `saveUnlocked`,
`isSessionRecord`, `movesValue` and the reason `OtherMode` are gone; the load and the save call
`acquireTransform` and `saveTransform`). A kind of record is an instance: `createStore({ mode = "unlocked",
game = ... })`, with its own `game` prefix so its stores are its own; one sharing `game` with a
session instance is kept out of the session's records by `isSessionRecord` (an owner, an epoch
above 0 or a release request: only an acquisition makes them), which `acquireUnlocked` refuses as
`OtherMode` and `saveUnlocked` never writes. `modeTransforms(mode)` gives the two writes of the
mode, kept as `context.transforms`, and the load loop and the save call them. `acquireUnlocked`
reads, refuses what this build cannot hold (erased, unreadable, newer, failed migration, a session
record) and prepares the data, and writes nothing: a load sends no call, and the first save comes
one renewal period later. A session keeps in `changed` each slice it changed (`commitSlice`, a
`beforeSave` collector, a migration at the load) with the revision last sent then; a save hands
`saveUnlocked` the slices no confirmed save carries yet, and it writes those and no other, lists a
migration only with the slice it shaped, keeps the slices it does not declare (S1), writes nothing
for a late copy of a save of this session that is already there (E2), and never writes over an
erased record or a value that is not a record. A save never ends an unlocked session: another
server's write is the rule, not a loss. `canMoveValue` answers false. `slice` refuses `totals` and
`uniques`, and `host.register` refuses a plug-in that declares `movesValue` (receipts, inbox,
drops; transactions when they land). Spec: `modeTransforms.spec` (two servers at once, a crash
loses only what was not saved, a quick hop keeps the changes of both servers on a first visit and
after, a session record refused, modules refused) and `saveUnlocked.spec`.

## 19. Values in memory

The model adopted from the immutability study (`docs/immutability.md` on `study/immutability`,
section 11), for A10.

### 19.1 Freeze

`deepFreeze` runs on every value handed out (`read`, `changed`, `beforeSave`, the result of
`update` and `apply`), in every environment by default. A slice may turn it off in production
(`freezeValues = false`); Studio and tests keep it on. It freezes only tables that are new since
the last value: an unchanged subtree is shared with the old value and is already frozen. Cost on a
live server: about 90 µs for an operation on an inventory of 2,000 items, 1.3 ms once at load
(requirements, section 0).

### 19.2 Writing modes

| `writes` | What `run` and `edit` get | What the library does after | For |
|---|---|---|---|
| `"copy"` (default) | a private deep copy, which they may change in place and return | `restoreByOrigin(new, origins)`: every table of the new value equal to the table of the old value it was copied from is replaced by the old one (sharing by origin, kept across moves and removals); then the new tables are frozen | small and medium slices: about 60 µs on 50 quests |
| `"clone"` | the frozen value itself | nothing to restore: the operation cloned along its path; a forgotten clone raises on the frozen table and changes nothing | big slices: a deep copy of 12,349 tables costs 4.5 to 6.4 ms on a live server |

The copy records, for each table it makes, the table it came from (`copyWithOrigins`), so
`restoreByOrigin` compares by origin and not by position: a positional comparison loses sharing
for every item a removal shifts. Both are in `src/libraries/`, and the immutability study runs the
same files as its option B-origin. A frozen table in the result is a table of an old value the game
put back: it is kept as it is and never written into. `runWrite` runs a game function in the mode
of its slice, or of its operation, whose own `writes` overrides its slice's. It times each
copy-mode run, copy and restoration included; in Studio, above `ControlFormat.COPY_WARN_SECONDS`
(1 ms), `warnSlowCopy` warns once per slice, naming the slice and `writes = "clone"`. `run` keeps
its type in both modes; `nil` still refuses. A new value is frozen as soon as the run returns,
before it is measured and checked, so its tables join the caches of 19.3 and 19.4 and a later step
of the same `applyAll` cannot change it in place.

**No draft.** A proxy that records writes cannot make `pairs`, `ipairs`, `next`, `table.find`,
`table.concat`, `table.unpack` or `table.remove` see it (section 0 of the requirements): those are
exactly what plain Luau uses, and they would be silently wrong.

### 19.3 Totals cached per item table

A total declared with `perItem(items, count)` keeps a weak cache from each frozen item table to
what it adds, and from a frozen item list to its sum. Since a table is immutable and an unchanged
item keeps its identity, only new tables are counted: 235 µs to 36 µs for the full pass on the
inventory of 2,000 items. The declaration stays a function of the slice, so `measureValuables`,
the registry and the types are unchanged (written in `valuables` since 35.7):

```luau
valuables = {
    materials = Kura.perItem(function(data: Bag)
        return data.items
    end, function(item: Item)
        return if item.kind == "material" then item.count else 0
    end),
}
```

A table that is not frozen (a slice whose freeze a live game turned off) is counted every time, so
the cache is sound whatever the options. An amount written as a plain function keeps the full
pass, and so does a set of ids.

### 19.4 Checking only new tables

`checkSlice` walked the whole slice at every edit (10 ms on 178 KB). It now walks only the tables
that are not in the slice's weak `checked` cache: a frozen table checked whole once cannot have
changed. `containsBuffer`, `isStorable` and `estimateBytes` take that cache (`known`) and skip what
it holds; `estimateBytes` fills it with each frozen table's size once the value passed, so the size
of a value is its new tables' estimates added to the known ones. The estimate is never below what
`JSONEncode` writes (requirements, section 0); a slice whose estimate passes its limit is measured
again by the engine's encoder before it is refused, so no refusal is decided on the estimate. A
slice with a serializer is checked whole on its stored form, which the serializer makes new at every call.
The property spec `checkSlice.spec` runs 6,000 random edits (some invalid: a buffer, a string that
is not UTF-8, NaN, holes, mixed keys, a value too large) and checks that the incremental check
refuses exactly what the full one refuses. `lune run devchecks` times both
([`values.md`](values.md), section 5).

## 20. Development checks

### 20.1 The double run

With `doubleRun` on, `runWrite` calls the game's function twice on the same input: two private
copies in copy mode, the same frozen value in clone mode. `findDifference` compares the two new
values, then the two results, and names the first path that differs. In Studio and tests the
operation or the update raises with that path, before anything is kept; in production it is
reported through `report.fail` and the first run's value is kept. It catches randomness, clocks and
state captured and changed by the run (an idea from Skilift).

### 20.2 The replay check

With `replayCheck` on, a session keeps a log of what it applied since its last confirmed save, per
slice with the check on: an operation with its arguments, deep-frozen when logged, and the mode it
ran in; an edit with its closure; a value a `beforeSave` collector brought in, logged whole, since a
collector exists to bring state from outside. Each entry keeps the value it left in memory. At
each save, after the collectors, `replayLog` runs the entries again in order from the slices as
last saved, and compares each new value with the one the entry left: the first entry that differs
is named, with the path. Then each slice in memory must be the value its last entry left, or it
was changed outside the library's writes. The difference goes to `report.fail` in every
environment, and the save goes on. A confirmed save drops the entries it covered and makes the
slices it sent the new base; a failed or unknown one keeps the log whole. The log is capped at
`ControlFormat.REPLAY_MAX_ENTRIES` (512); past it the replay of that save is skipped with a
warning, and the log starts again from memory at the next confirmed save. The replay catches what
a double run cannot: a function that read state that changed between the call and the save, an
argument changed after the call (a buffer written in place), a total maintained by game code
outside the library.

Both checks need the operation to be pure, which the contract already says (A4); they are how
the contract is enforced. Their cost on the inventory of 2,000 items in clone mode
(`lune run devchecks`, values.md section 5): the double run adds about 2.3 ms to an `apply` of
1.8 ms, and the replay about 2.4 ms per operation at the next save. That is why both stay off by
default in production and forced in Studio and tests (C4).

### 20.3 Yield detection

`callGame(detect, fn, ...)` runs a function of the game in a coroutine made for the call, through
`safeCall` (section 21), and answers like `pcall` with the failure first: nil and every value the
function returned, or the `Failure`. Both are typed `<T..., A...>`, so a function that returns
several values, or none, needs no closure around it. If the coroutine is not dead after the
resume, the function yielded: the answer is a `Failure` of kind `Yielded` whose traceback is the
suspended thread's stack, and the thread is closed with `coroutine.close`, as the owner's `noYield`
does, so the rest of the function never runs whoever resumes the thread later (Lune does nothing
when it resumes a closed thread; the engine is the measurement `closedThreadResumed`).
`Failure.kind` is `Raised` or `Yielded`, both reasons, so a caller refuses with the kind as it is,
and `failureVerb` names it in a report. With `detectYields` off it is `safeCall` alone. Games get
the same check as `noYield(fn, ...)`, which raises, and `checkGameCode` in the testing entry.

One coroutine covers each step: `runStep` (an operation's `run`, totals, uniques, the slice's
validator and serializer through `checkSlice`, and `once`) and `runEdit` (an edit, its check and its
totals) run inside one `callGame`, so a yield anywhere in them refuses the step with nothing kept.
At a load, each serializer, migration and validator runs through it and a yield refuses the load with
`Yielded`; at a save, the serializers of `encodeSlices` do, and a yield fails that save. A `beforeSave`
collector that yields leaves its slice as it was; a listener of `changed` or of any signal of the
instance, an `allow` hook (the game's and a plug-in's), a binder of `observe` and a plug-in's
`afterSave` that yields are reported and refuse nothing. The grant of a receipt runs through
`host.within`, which always checks: a grant that yields is stopped, and one that changed the data
before it failed keeps its purchase id with that change, so a replay never grants it twice.
It needs no engine event, which matters because `PostSimulation` does not fire in a Luau Execution
task, and it never yields itself.

The cost, measured by `lune run devchecks` (values.md, section 5): 2.3 µs per call against 0.5 µs
for `safeCall`, one call per operation; an operation on the inventory of 2,000 items costs 1.8 ms
with the check or without it, the difference being under the noise of the run. `detectYields`
stays on by default in production.

### 20.4 Validation at every write

`validateEveryWrite` is an option of `ControlFormat` like the other development checks (instance
and slice, off by default, forced in Studio and under the test world, where turning it off warns
once). With it on, `checkSlice` checks each new value of the slice whole on its stored form,
whatever its cache of checked tables holds (19.4): the serializer runs, and the one walk of
`isStorable` is asked for the depth of a stored form (`SliceFormat.MAX_DEPTH`) and for the path
of what is wrong. A serializer that writes a form the service would refuse is so found at the edit
that caused it (section 22). With it off, an edit checks its new tables only, and the save still
validates what it sends. The depth is the one rule of the stored form that runs at every edit
whatever the option says: a value nested too deep would fail every later save of the record, its
release included. A frozen table the check skips keeps how many tables deep it is (`heights`), so
nesting a known value under new tables is refused at the edit that does it
(`depthAtEveryEdit.spec`). A default is checked whole at its declaration either way. Spec:
`validateEveryWrite.spec`.

### 20.5 Changes that change nothing

An edit or an operation that returns the very table it was given leaves the slice as it is: no
`changed`, no replay entry, nothing new for the next save to write. In copy mode, `restoreByOrigin`
returning the old root means the same thing. An operation still answers its result and still
fires `applied` with no delta, so a module that counts applications (receipts) sees it.

## 21. Results and errors

- **One `Result`**, defined in `ResultTypes.luau` with the reasons and exported by
  `KuraTypes.luau` under the same names, imported by every module (the copies of
  `ReceiptTypes` and `InboxTypes` were already gone when version 7 was built). A spec
  (`KuraTypes.spec`) fails if another file of `src/` defines a result shape.
- **`Reason`** is a union of string literals in `ResultTypes.luau`: the core's reasons on a call
  (`NotLoaded`, `Releasing`, `Closing`, `Refused`, `NotConfirmed`, `Busy`, `Closed`, `Limited`,
  `Invalid`, `TooLarge`, `Duplicate`, `SeveralRecords`, `Raised`, `Yielded`,
  `UnknownOperation`, `PluginFailed`, `NotReserved`), on a load (`Cancelled`, `Timeout`, `Corrupt`,
  `NewerData`, `MigrationFailed`, `Erased`, `Unresolved`, `OtherMode`, `Held`), on a teleport
  (`SaveFailed`, `SaveUnknown`, `NotOwned`, `SendFailed`, `ReloadFailed`; `TeleportRefusal` names
  the ones `teleportAsync` answers, `Busy` among them) and the modules' (inbox: `SameRecord`, `NoTarget`,
  `OutboxFull`, `SessionEnded`; drops: `AlreadyDropped`, `NotOnGround`; transactions: `Aborted`).
  The list with what each means is in `docs/reference/api.md`. `Moved.reason`, `Tried.reason`, the
  plug-ins' `allow`, `moveBlocked` and `changeBlocked`, and every internal refusal are typed
  with it, so a reason cannot be added anywhere without being added here. One union, so a game
  matching on `result.reason` can end with a helper taking `never` (35.5; `Kura.advice` does), and both solvers report a missing branch. The old solver narrows the tag and not the table, so the match is on
  `result.reason`, never on `result`. `bench/fixtures/matchEveryReason.luau` is that match;
  `lune run analyze` writes it again once per branch with that branch removed and requires each
  copy to be reported, under both solvers.
- **The old solver widens literals in two places**, which the code works around: a local
  narrowed by `~= nil` from an unannotated multiple return (`local reason, detail = f()`) becomes
  `string`, so such locals are annotated with `Reason?`; and a generic instantiated with a literal
  union (`safeCall` on a hook returning `Reason?`) widens it, so a hook that returns a reason is
  called through `safeRun` with the result assigned to an annotated local.
- **`safeCall(fn, ...)`** in `src/libraries/` replaces `attempt`: it calls `xpcall` with a handler
  that calls `debug.traceback(message, 2)` itself, so the traceback is the error's own stack, and
  returns `{ ok = true, value }` or `{ ok = false, failure = { kind, message, traceback } }`
  (`LibraryTypes.Caught`: the libraries know nothing of `Reason`). **`safeRun(fn, ...)`** is the
  same for a function that returns nothing, and answers the `Failure` or nil. Every listener,
  cleanup, collector, binder, plug-in hook, serializer, migration, `validate` at load, `run` and `edit`
  the core calls goes through one of them. An `edit` or a `run` that raises is refused with
  `Raised`, the `Failure` in `detail` and its traceback to `report.fail`; nothing raises through
  the core. An operation's `totals` and `uniques` run inside the same call as its `run`.
  `callGame` (20.3) is `safeCall` with the yield check in front, and the thread of what yielded
  closed: game code goes through it, and what is not game code (a sink, a cleanup, a module's
  own call) through `safeCall` and `safeRun`. These three are the only functions of `src/` that
  catch an error for its stack; `askHook` is the one place a hook that answers a reason is asked (the
  game's `allow`, a plug-in's `allow`, `moveBlocked` and `changeBlocked`).

## 22. The stored form

What a slice is between `JSONDecode` and its serializer, and between its serializer and `JSONEncode` (I6).

- **`validateSerialized(stored)`**, pure, runs on each slice of the decoded record in
  `prepareLoad`, before the serializer: only nil, booleans, finite numbers, strings that are valid
  UTF-8, buffers, arrays with no holes and maps with string keys, nested under
  `SliceFormat.MAX_DEPTH` (100 tables), and no table that contains itself. It is the walk of
  `isStorable`, the one set of rules of the library for what a data store takes, asked for that
  depth and for the path of what is wrong (the path is built on the way back from a refusal, so
  a value that passes pays nothing for it). A refusal is `Corrupt` with the slice and the path
  (I4). It runs on the slices the build declares
  and those its record migrations read, before the record migrations.
- **After the serializer**, what the next save would write, the value through its serializer again, goes
  through the same `isStorable` as an edit. This is not redundant: `JSONDecode` keeps bytes that
  are not UTF-8, so a value read back can hold a string `JSONEncode` will refuse, and its save
  would fail while the other side of a transfer saves. The check is on the stored form and not
  on the live value, which may rightly hold bytes that are not UTF-8 in a string its serializer stores
  as a buffer (`serializers.bytes`).
- **At the save**, `encodeSlices` validates the stored form before the transform is sent: a
  refusal raises there, with the slice and the path, and the save is `Failed` with nothing sent;
  in Studio and tests at every write (20.4). A form that is reused by a renewal (23.2) was
  validated when it was made and is not walked again.
- **Sizes** come from the engine's own `JSONEncode` through the `json` port (`measureBytes`),
  never from a fixed rule: Studio and live servers were seen to write buffers differently
  (requirements, section 0).

## 23. The edges of a session

### 23.1 Teleport (E9)

`teleportAsync(id, send, cancelled)` where `send` is the game's call to `TeleportService` (the
library names no Roblox API, so the game hands over the call), and `cancelled` says that the player
left this server meanwhile. It yields and returns a `Result` whose reason, a `TeleportRefusal`,
says which step stopped:

1. Stop value moving and make the profile read-only (`update` and `apply` answer `Releasing`, the
   reason of a session that releases). The session is `Teleporting`.
2. Wait for a slice a plug-in reserves and a `beforeSave` collector feeds, as a release does
   (`awaitCollectable`, 7.2), for one renewal period at most: the write of step 3 is the
   last call of the collectors and is tried once, so a slice it had to skip would lose what they
   held. A slice still reserved then cancels the teleport with `Busy`: nothing was written and
   the session is `Held` again.
3. Save and release in one write (6.2), as P4 does on a request, tried **once**: the lane carries
   it as its own kind, `teleport`, behind a save in flight and merged with a queued one
   (`mergeSaveKinds`).
4. On `Saved`, call `send`. If it raises, load the record again on this server: it is free, so
   the load does not wait. The answer is `SendFailed`, or `ReloadFailed` when that load failed;
   the player then has no session here, which `sessionLost` announces.
5. On `Failed`, cancel (`SaveFailed`): the write cannot have landed, the session is `Held` again
   at once and lets value move again after its next `Saved`, as after any failed save.
6. On `Unknown`, cancel (`SaveUnknown`), and settle in the background (`resolveTeleport`): the
   session is `Resolving` and sends ordinary saves at the pace of the retries of a failed save.
   One that commits proves the release had not landed, and the revision check keeps it from
   landing later: the session is `Held` again. One that finds its own release in the key (8.2)
   ends the session, and the record is loaded again here. **Until then the profile stays
   read-only**: what the player did in between would be lost with a session that turns out to be
   over, and "nothing lost" is what E9 asks of this path. An outage that starts on the write of a
   teleport therefore keeps that one profile read-only until the service answers.

The game learns of a record loaded again through `loaded`, and reads the new session with
`sessionOf(id)`; `bindPlayers` does so for the visit it follows. A release asked for while a
teleport is not settled (the player leaves, a newer load of the same record starts, the server
closes) takes the record like any release: the answer is `Releasing` or `Closing`, **`send` is
not called even when the write that released the record was the teleport's own** (it is told
by `releaseGate`, since both releases end with the same `Saved`), and nothing is loaded again
after it. Nothing of value goes in `TeleportData`.

Two edges need to know who is present, which only `bindPlayers` does (a game with its own policy
does the same from its own handlers):

- **`TeleportInitFailed`.** The players port has `teleportFailed`, the event of
  `TeleportService` (its listener is given the player and the `TeleportResult`, by name). For a
  player of a live visit who holds no session and has no load running, `bindPlayers` loads the
  record again, unless the result is `IsTeleporting`: an earlier teleport of the player is still
  under way, and the record stays released for its destination. A player who still holds a
  session keeps it.
- **One load at a time.** The core counts the reloads it may run itself, from the call to
  teleport until its reload answered (`host.reloading`). A load of `bindPlayers` (an arrival, a
  TeleportInitFailed) waits for such a reload and takes its session, so the two never cancel each
  other, and a load of `bindPlayers` that still answers `Cancelled` (another load took over)
  kicks nobody.
- **A reload nobody waits for.** A player who leaves while the library loads their record again
  (after `SendFailed`, or after an unknown write that had landed) has no session to release yet,
  and a game that gave no `cancelled` cannot stop that load. `bindPlayers` remembers a visit that
  ended with its session already over, for `LOAD_TIMEOUT_SECONDS`, and releases at once the
  session `loaded` announces for it when that load is the library's reload: a load the game
  makes itself meanwhile is left alone. Without this the record was renewed until the shutdown.

The spec `quickRejoin` plays a load, a release and every way a teleport fails, and makes the
player leave, or leave and rejoin at once, before and after each data store call of the story:
no session and no renewal for a player who is away, never two sessions, nothing lost.

**In the model** (17). A release that can be cancelled is a step the session protocol did not
have, so `Session.tla` has it: `Teleport`, the reply that is known not to have left, and the
phase `resolving`. Cancelling on an unknown outcome while keeping the lease is the broken variant
`Session_TeleportCancelBlind`, which TLC fails in eight states: the release had landed, and the
former holder still passed its lease check on a record that no longer named it.

### 23.2 Renewal without rewriting (E10)

`saveSession` keeps, per slice, the stored form written by the last confirmed write and the live
value it came from (`session.forms`). At a renewal, a slice whose live value is the same table as
then (identity is enough, values being immutable) reuses its stored form: no serializer, no
`checkSlice`, no `measureBytes`. The write still carries the whole record, so it stays a complete
state. A spec counts serializer calls during a renewal with nothing changed: zero.

Identity is only enough while nothing can change a value in place, which the freeze of values
enforces. A slice that does not freeze what it hands out (`freezeValues` off for it, a tunable in
production) has its table encoded and validated at every save, as before: a change made in place
would otherwise never reach the key. A slice with no serializer keeps its live value as its own form,
so the validation of the stored form (section 22) is not run again on a value that did not
change.
A slice that changed is still encoded twice, once by the check of the edit and once by the write
that follows; keeping the form of the check is left for the day a measure asks for it.

The budget: a renewal every `SessionFormat.RENEW_PERIOD_SECONDS` costs `60 / RENEW_PERIOD_SECONDS`
writes per player per minute, a little more with the jitter. The scenario `fullServerRenewals`
records the share of the server's and the experience's write budgets renewals take, under the
budgets of section 0 of the requirements, and the period is chosen so that share stays under
`SessionFormat.RENEW_BUDGET_SHARE`, 0.35.

Measured on the bench, 40 seeds: fifty records held for an hour with nobody playing take
**26.3 % of the writes of the experience** at most (1,300 a minute with fifty players) and
**16.6 % of the `UpdateAsync` budget of the server** (2,060 a minute), with no throttle code. The share of the
experience grows with the number of players towards a third, the 6.7 renewals a minute against
the 20 writes a player brings, and never passes it: the base of 300 writes is what keeps a small
server under. An Open Cloud tool draws on the same budget (requirements, section 0), so what is
left for saves on demand, transfers and tools is about two thirds. The same measure on the real
service is the `renewals` part of the core suite (`bench.md`).

### 23.3 Threads the library wakes (E12)

`createGate` wakes a waiter with `tasks.resume(thread, arrived)` instead of `coroutine.resume`.
The `Tasks` port gains that member, the thread form of `spawn`: on Roblox it is
`task.spawn(thread, arrived)`, which resumes the thread at once, so the order the gate promises (a
waiter runs before `open` returns) is kept; `task.defer` would break it. The waiter's thread is
then resumed by the engine, and when it ends the engine knows. The memory world, the manual
ports of the modules and the bench implement it with `resumeThread`, which sends what the thread
raises to their report. Every gate of the library takes it: the lanes, `callWithin`, the end of a
session, the shutdown of the plug-ins, and `Pending.awaitAsync` of the transfers.

`closeSessions` parks on no gate at all: it looks at the sessions it waits for every
`CLOSE_POLL_SECONDS` with `tasks.wait`, so the thread `BindToClose` called is only ever resumed by
a wait of the engine and returns on it, at most a tenth of a second after its last release. The
real-server measure of section 16 says what the shutdown cost before.

Proved by `runApart.spec` on its fake engine (a waiter woken through the port returns to the
engine, also when its wait ran out; one woken by `coroutine.resume` does not), by
`closeSessions.spec` (the callback comes back from `tasks.wait`, and a thread parked in
`releaseAsync` is woken through the port), and on real servers by role C of the core suite, which
ends on `releaseAsync` with no thread apart.

### 23.4 The request budget (E3, E6)

The library never takes the share of the request budget a game keeps for its own data stores.
The share is the option `budgetReserve`, from 0 to under 1, **0.5 by default**: the renewals take
a third of what a player brings (6.7 of 20 writes a minute at a period of 10 s with its jitter,
26.3 % measured by `fullServerRenewals`), a join and a leave one write each, so half leaves the
library room for the saves a game asks for, and the game the other half and the whole base of the
experience.

**Two limits, because Roblox has two** (requirements, section 0).

- *The experience.* Its budget cannot be read from a server, so the library counts its own
  writes over the last minute (`createBudget`, one count per server: every instance made over
  the same services adds to it, and `createRobloxServices` hands every call over one engine the
  same window and pause (`serverShareOf`), so a store of players and a store of worlds made with
  no `services` option do not each take the whole allowance) against what the players of this server bring,
  20 a minute each, less the reserve. If every full server keeps to that, their sum keeps to it
  for the experience. The 300 a minute every experience has are never added to what the players
  bring: all its servers and every Open Cloud tool share them. They are the least a server
  measures itself against (`EXPERIENCE_BASE`): under fifteen players the allowance is the
  reserve's share of 300, because the periodic saves of so few players are a third of what they
  bring at most, and a handful of saves that cannot wait (a trade, a receipt, a visit) would
  otherwise fill an allowance of ten or twenty writes and stretch every renewal with no pressure
  on any budget. On the bench that stretch showed as more data lost by a crash and more
  transfers in doubt on small servers (`serverCrash`, `dataStoreOutage5Min`), with nothing
  gained. A small server holds its renewals back only for what it can see: a low server budget
  or a throttle code.
- *The server.* The budget port (`services.budget`, `GetRequestBudgetForRequestType` in
  `createRobloxServices`, which needs the `Enum` global) is read before a write that can wait.
  A committing `UpdateAsync` draws on the `UpdateAsync` and `SetIncrementAsync` budgets; each is
  left with the reserve of ten seconds of the server's rate (60 + 40 x players a minute).

**Three classes of writes** (`saveClass`).

| Class | Which writes | Under a low budget |
|---|---|---|
| `urgent` | a load, a release, a teleport, a save a module asks for (a receipt, a transaction), a retry after a failure, a periodic save 20 s after the last one | never waits; counted like the others |
| `changed` | a periodic save that carries changes, or whose slice has a `beforeSave` collector | waits once 95 % of the allowance is used |
| `renewal` | a periodic save with nothing changed | waits once 85 % of the allowance is used |

The room above 95 % is for the writes that cannot wait: without it a full server with a reserve
too large for its renewals went 3 % over its allowance on the bench.

**A renewal is stretched, never skipped** (`scheduleSaves`). At its deadline a save asks the
budget how long it must wait and is armed again for that time, at most until
`RENEW_STRETCH_SECONDS` (20 s) after the last save: one retry still fits before the exits close
at 25 s, and a taker, which waits 35 s, still sees a live holder. A wait is at least a second and
a low server budget is read again every two seconds: nothing spins on an empty budget. Each wait
is counted (`budget.deferred`).

**A throttle code** (`classifyThrottle`, by the names and texts Roblox documents) pauses every
write that can wait: about 5 s for a code of the server (`<Type>GameServerThrottled`, 301 to
306), 20 to 30 s for a code of the experience (`<Type>ExperienceThrottled`), whose budget every
server and every tool draws on. The retry of the save that met the code waits as long. The codes
of the newer limits stay `Unknown` for the lease (section 8) until a run on the real service shows
that a request refused with one never landed.

**`saveAsync` is limited** (`forcedSaveRefused`, E6): six a minute for one record, one per
renewal period, and none while the allowance has no room for a save that carries changes. A
refused save answers `Failed`, sends nothing and freezes nothing: the periodic save writes the
changes. The saves of the modules do not come through it.

**The writes of the modules count too** (review m145, point 4). A module writes through the data
store port of its host, `host.services.dataStores`, which counts each write against the same
window as it leaves (`countWrites`): the inbox deposit, the decisions of a transaction, a support
order, the shared pump. The core's own writes count themselves where they are sent and do not go
through it, so a write is counted once. The sweep of an outbox runs outside any instance and
counts in the window its services carry (`countSweepWrites`). A delivery, a write that can wait,
first reads the server's budgets through the port and is put off while either is under
`BUDGET_FLOOR` (`budgetIsLow`): the delivery loop looks again two seconds later, and the sweep
leaves the target for its next pass, as the shared pump waits before it sends. The decisions and
the prepares of a transaction never wait: a transaction under way has a deadline. Spec
`deliverRound.spec`: a burst of transfers under a fake budget port, every write counted once,
no delivery while the budget is low.

**What the period trades.** The renewal is the periodic save, so one number sets what a player
costs, what a crash loses and how long a record left by a crashed server stays out of reach
(the lease is three periods, the taker's wait three and a half):

| Renewal period | Writes per player per minute | Of the 20 a player brings | Lost by a crash, at worst | Takeover after a crash |
|---|---|---|---|---|
| 10 s (the period of the library) | 6 | 30 % | about 10 s | about 35 s |
| 20 s (a renewal stretched by a low budget) | 3 | 15 % | about 20 s | about 35 s: the lease does not change |
| 30 s | 2 | 10 % | about 30 s | about 1 min 45 |
| 60 s | 1 | 5 % | about 1 min | about 3 min 30 |

The period is a constant of `SessionFormat` today, not an option: a taker measures a holder's
silence against its own lease, so two builds with different periods could take a record from a
live holder. Making it an option needs the holder's lease written in the record, which is a
change of the protocol and of its model. What a game sets is the reserve: a larger one moves its
servers from the first row towards the second when their budget is short, and never further.

Proved by `scheduleSaves.spec` (the stretch within the lease, changes before renewals, a low
server budget read every few seconds and not in a loop, the pause after each code, `saveAsync`
limited), by `createBudget.spec` and `classifyThrottle.spec`, and on the bench by `reserveKept50`
and `reserveKept100`: a full server whose game spends its whole reserve while tools use the base
of the experience. With the default reserve at 50 players the library writes at most 35.6 % of
what its players bring in any minute; at 100 players with a reserve of 0.7 it stays under the
30 % it is left (593 writes in its worst minute for 600 allowed), with no throttle code. With the
budget turned off the same scenario meets the limit of the experience. On real servers the
measure is the role D of the core suite (`budgetHold`, `bench.md`).

Not covered: the reads. A load polls with fresh reads, a dozen for a wait of 35 s, against 40
reads a minute a player brings; they are neither counted nor held back.

### 23.5 The size of the whole record (E7)

Each slice has its limit (`maxBytes`), and seventeen slices at the default pass what a key holds.
Two checks close that.

- **At the edit** (`recordRefusal`): the sizes of the declared slices are summed, each as
  `checkSlice` or the load measured it (`sliceBytes`, kept by value), and a write that makes its
  slice larger while the sum is over `RECORD_MAX_BYTES` (3 MiB) is refused with `TooLarge`. A
  slice may always shrink. The mebibyte left under the limit of a key is for the zones of the
  plug-ins and the slices of other builds, which an edit does not see. The steps of a committed
  transaction are not refused by it, nor by the slice's `maxBytes` (11.4, "Decided steps and the
  size limits").
- **At the save** (`sendSave`, `recordBytes`): the record is measured in the transform, on the
  size the service computes, and one whose JSON would reach `VALUE_LIMIT_BYTES` (4,194,304: the
  service accepts 4,194,303, section 0) is not sent. The save answers `Failed` and says the size.

The size is the sum of the parts: the JSON of an object is its fields side by side, so the
length of the record is the length of its shell (`format` and `meta`) plus, for each slice, its
key and its stored form. A form that did not change keeps its length, so **a save encodes each
changed slice once, and a renewal with nothing changed encodes no data** (E10). `JSONEncode` of
the whole record is never called by the library; the service does its own.

A record over `RECORD_WARN_BYTES` (1 MiB) is reported once per session (`record.large`), and so
is, once per instance, an average over it across the records a server holds
(`record.averageLarge`, `watchRecordSize`): storage is billed past 1 MB a player (section 0).

On a record of one megabyte in Lune, with the bench's emulation of `JSONEncode` in plain Luau
(`lune run savepath`): validation of the changed slice 8.6 ms, its size 56.9 ms (one encoding),
the size of an unchanged record 0.02 ms, a deep copy 8.1 ms and its freeze 3.1 ms. The engine's
encoder is faster than the emulation; the same measure runs on a real server as
`savePathLargeRecord` of the conformance suite.

Proved by `recordSize.spec` (the refusal at the edit, 4,194,303 saved and one byte more not
sent, the two reports, one encoding per changed slice) and `recordBytes.spec` (the sum equals the
length of the whole, to the byte).

### 23.6 Announced restart (E8)

`game.ServerRestartScheduled` reaches the core through the port `server.restartScheduled`, which
gives the earliest time of the restart in seconds since the Unix epoch (the `UnixTimestamp` of
the event's `DateTime`; requirements, section 0). `restartSessions` then does two things:

1. **At the announcement, every held record is saved**, each through its lane, at once
   (`saveHeldSessions`). Whatever follows, a player loses at most what they did since.
2. **`RESTART_SAVE_LEAD_SECONDS` before the announced time, every held record is saved again.**

Both saves are asked for through the lane, as a module's save is: the request budget counts them
and never holds them back (23.4).

**Nothing is closed and nothing is released.** The platform says a restart may happen well after
the time it announced. An earlier version closed the sessions a minute before that time, as
`BindToClose` does: the players who stayed then saved nothing until the server really stopped,
and a load answered `Closing` for all that time. So the sessions go on with their periodic saves,
a player who joins is loaded, and the real shutdown is handled as any other, by `BindToClose`
(7.7), measured at 1.5 s for three records in Studio (requirements, section 0). What the next
server of a player waits is what it waits after any close.

The time left is read on `os.time`, the only clock that shares an origin with the announced
time. It is no safety rule: a clock that is off moves the second save, and neither the periodic
saves nor `BindToClose` depend on it. A restart announced with less notice than the lead is
saved once, at the announcement; a later announcement replaces the timer of an earlier one; a
server already closing ignores an announcement.

Proved by the spec `restartSessions` on the memory world (`announceRestart`): saved at the
announcement, saved again at the lead with every record still held and a new player loaded, a
restart ten minutes late that finds the periodic saves still running and is closed by
`BindToClose`, a short notice, a second announcement, a store that fails at the second save. On
the bench, `restartAnnounced` (the restart up to five minutes late) and
`restartAnnouncedSlowStore` run it with fifty players and the invariant E8 (`checkRestart`): both
saves land within eight seconds, and no record whose player stayed is released before the close.

## 24. Migrations per step and across slices

### 24.1 A validator per step (S5)

```luau
export type Migration = {
    name: string,
    up: (old: unknown) -> unknown,
    down: ((new: unknown) -> unknown)?,
    validate: ((value: unknown) -> boolean)?, -- checks `up`'s output before the next step
}
```

`runMigrations` checks each step's output with its `validate` when present, and the last one with
the slice's `validate`. A failure refuses the load with `MigrationFailed`, naming the slice and the
step; the record is untouched (10).

### 24.2 Record migrations (S6)

Decided for removal (version 9 of the requirements): moves become steps of the receiving slice,
and the record keeps a number per slice instead of names ([section 30](#30-serializer-and-migration-lists)).
Removed from the code by part 1 of section 30 (30.12); the moves that replace them come with part
2. This section is kept as the record of what they did.

```luau
export type RecordMigration = {
    name: string,
    reads: { string }, -- slice keys
    writes: { string },
    up: (slices: { [string]: unknown }) -> { [string]: unknown },
    down: ((slices: { [string]: unknown }) -> { [string]: unknown })?,
    -- each called with the slices touched, by key, before and after: the same value in both shapes
    -- any: the stored shape of an older build, which the game describes with its own type.
    totals: { [string]: (slices: { [string]: any }) -> number }?,
    loses: { [string]: boolean }?, -- totals this migration may lower, by name
}
```

Declared on the instance (`store.recordMigration`), after the slices they write, they run in
`prepareLoad` on the copy, on the **stored form** of the slices (after `validateSerialized`,
before any serializer and before the per-slice migrations), in declaration order
(`runRecordMigrations`). A key in `reads` and not in `writes` is removed by the save that stores
the result (`Prepared.removed`, carried by the session to `saveTransform`): a rename is
`reads = { "pets" }, writes = { "companions" }`. What `up` writes is validated as a stored form,
and must be a key of `writes`.

- **Totals.** The slices of a build may not declare the old shape any more, so the migration
  measures value itself: each function of `totals` is given the slices it touches before the
  migration and after it. Any change refuses the load with `MigrationFailed`, except a lowered
  total listed in `loses`: a record migration moves value and never creates it, so a split that
  copies an item is refused as surely as one that drops it. The declaration is refused when a slice
  it writes declares totals and the migration declares none.
- **Listing.** A migration that ran is listed as `"<slice>/@<name>"` under every slice it touches (the `@` is a namespace of its own: a step of a slice with the same name, declared or left by an older build, is never taken for it, and no migration of a slice may start with it),
  so a build that declares any of them and not the migration refuses the record with `NewerData`
  before the lock (S3). A record that holds none of the slices it reads (a new player) lists it as
  done.
- **History.** A written slice that was not read takes over the history of the slices read: a
  migration it declares runs only when none of them lists it, so a rename does not run again what
  ran under the old key.
- **Declaration.** Refused: a name with a slash or used twice, a name a migration of a touched
  slice uses, a written slice not declared yet, a read slice the build still declares but does not
  write (it would be removed and reset).
- **Two steps.** The two-step deployment of 10 is not built in version 7 of the core: every
  migration, record or slice, applies at once, and `down` is kept for when it is.
- **Proofs.** Specs `runRecordMigrations.spec` (rename, merge, split, a split that drops or
  doubles an item, history) and `declareRecordMigration.spec` (through an instance: the rename and
  the removal in one write, a second load that runs nothing, an older server that refuses without
  writing); scenario `sliceRenamedDuringRollout`, where a record holding the game's data under
  both keys counts as corrupt.

## 25. Player text (E11)
n**Removed 04/12**, outside the library's job: this section is history (text filtering is `TextService`).

A module, `playerText` (`modules/playerText`), since filtering yields. It registers no
plug-in: it reads no zone and moves no value.

- The stored value is `{ text: string, author: number }`, made by `playerText.entry(text, author)`
  (valid UTF-8, at most `maxLength` characters, a user id) and checked by `isEntry`, the slice's
  `validate`. The slice never holds filtered text.
- `playerText.showAsync(entry, viewer?)` returns the filtered string, or nil after a failure; it
  calls `FilterStringAsync(text, author, context)` once per text and author (`filterOnce`), then
  `GetNonChatStringForBroadcastAsync`, or `GetNonChatStringForUserAsync(viewer)` once per viewer.
  Calls in flight are shared through a gate. `playerText.show` never yields: it answers from the
  cache and starts the filter in a thread of its own.
- The cache is per server, at most `MAX_ENTRIES` texts, the oldest dropped first, each kept
  `CACHE_SECONDS` so a change of the filter reaches long-lived servers. A failure is kept
  `FAILURE_RETRY_SECONDS`, during which nothing is shown and the filter is not asked again.
- On a failure the caller shows nothing (or a placeholder of its own), never the raw text.
- The engine comes in through a port, `TextFilter` (`createRobloxTextFilter` over `TextService`).
- Which `TextFilterContext`, and whether an author who is not in the server can be passed, are
  measured by the conformance measurement `filterAbsentAuthor` (a Luau execution task has no
  player, so its authors are all absent). Until a run of it is recorded in section 0 of the
  requirements, the module defaults to `PublicChat`.

## 26. Alerts and test layers

- **Native DataStore alerts first** (X3): a game in production sets up Roblox's own DataStore
  alerts with a webhook before any collector of ours; `getting-started.md` names them, and the
  real-server trial checks one arrives.
- **Studio multiplayer on the second PC** (requirements, section 8): driven through the community
  Studio MCP server, with the CI test experience and stores named per run. A script of the bench
  plays one server and two or three clients: join, play, leave, teleport (if `TeleportService`
  works in Studio, otherwise the destination server is given the arrival context by hand), the
  filter case with the author present then gone, and a close with players for E12.
- **Shadow mode** in production: an adapter that mirrors each write of the game's old system into
  the library's own stores, a comparison job that reads both and reports differences by slice and
  player, then a switch (X1) that moves the truth a share of players at a time.
- **Structured logging** (X7, as built). The report port has an optional `log(event)`: a
  `LogEvent` with a `level` (`debug`, `info`, `warn`, `error`), a `step` (`acquire`, `takeover`,
  `releaseRequest`, `renew`, `save`, `release`, `canMoveValue`, `transfer`, `transaction`), the fields
  of the session (`record`, `user`, `session`, `epoch`) and of the step (`outcome`, `operation`,
  `counterpart`, `durations`), and the one-line `message` `formatLog` builds from them. `logStep`
  emits the `debug` event of a step while `context.debug` is on: the option `debug` at creation,
  then `store.setDebug(on)` live, which a game wires to a switch, ConfigService or an admin
  command. Callers that would build costly fields ask `context.debug` first, so nothing is
  allocated while it is off. The load logs `acquire` (or `takeover` when it took a holder that
  stopped, `releaseRequest` when it asked), every write 2 logs `renew` (the kind
  of save the timer asks the lane for), `save` or `release` with the duration of the call, a save
  that finds a request logs `releaseRequest`, and `announceCanMoveValue` logs `canMoveValue` (outcome
  `Yes` or `No`) when its answer changes. Modules log through `host.log(step, session, fields)`:
  the inbox logs a transfer sent, credited or parked, and transactions log the phases of each
  participant as `transaction` events with the id of the transaction (`Prepared` or
  `NotPrepared`, `Committed` or `Aborted`, `Applied`, then `ResolvedApplied` or `ResolvedAborted` when a saved write recorded the
  outcome). The Roblox sink prints one line per event
  (`warn` for the two upper levels), which `LogService.MessageOut` sees; the memory world keeps
  the events in `world.logs`; a game puts its own function in `services.report.log`. `logStep`
  hands each event to the sink in a thread of its own (`tasks.spawn`), so a sink that yields never
  holds a step inside a call that promises not to yield (`applyDelivery`, an operation).

## 27. Work for version 7

Each item, the requirement it serves, the section of this design, and what will prove it.
"Scenario" is a bench scenario to add; "spec" a Lune spec; "case" a conformance case on the real
service; "layer" a test layer of requirements section 8.

| # | Work | Requirement | Design | Proved by |
|---|---|---|---|---|
| 1 | `ControlFormat`, `resolveOptions`, unknown options refused, development checks forced | C1, C2, C4 | 18.1 | spec: each option at each scope; unknown name refused; a forced check stays on in Studio and test modes; the requirements' table matches `ControlFormat` |
| 2 | The `unlocked` mode (removed 03/12, owner) | C3 | 18.2 | spec: slice with `totals` refused; modules refuse to attach; scenarios of the core run against what the mode states |
| 3 | Freeze by default everywhere, per-slice override in production | A10 | 19.1 | spec: mutation of a read value raises in live mode by default; bench: summaries identical frozen and not (done by mission 17) |
| 4 | `writes = "copy"` with `copyWithOrigins` and `restoreSharing`; `"clone"`; per-operation override; Studio timing warning | A10 | 19.2 | spec: sharing kept across moves and removals; forgotten clone raises; warning above the threshold |
| 5 | Totals cached per item table | A10 | 19.3 | spec: random edits, cached totals equal the full pass |
| 6 | `checkSlice` on new tables only | A10, E7 | 19.4 | property spec: incremental and full checks refuse the same values; spec bench: time on 178 KB |
| 7 | Double run | A11 | 20.1 | spec: clock, random, captured counter, outside table each reported |
| 8 | Replay check and its bounded log | A11 | 20.2 | spec: outside state, buffer written in place, total kept outside; sweep with both checks on reports nothing |
| 9 | `callGame`: yield detection on every call to game code | A12 | 20.3 | spec per kind of game function: `Yielded`, slice unchanged; listener reported; spec bench of the cost |
| 10 | Unchanged return fires nothing | A5 | 20.5 | spec: `update` returning its argument fires no `changed` and marks nothing dirty |
| 11 | One `Result`, the `Reason` union, `safeCall` replacing `attempt` | A6, A13 | 21 | analysis under both solvers of a fixture matching every reason, and of one with a branch missing (must fail); spec: traceback names the raising function |
| 12 | `validateSerialized`, validation after decode, at every write in Studio | I6 | 22, 20.4 | spec: each invalid UTF-8 kind and refused shape in a stored record gives `Corrupt`; case `invalidUtf8` on the real service |
| 13 | `teleportAsync` | E9 | 23.1 | scenarios `teleportSaved`, `teleportSaveFailed`, `teleportSaveUnknown`, `teleportInitFailed`; layer 3 |
| 14 | Renewal reusing the stored form; budget share | E10 | 23.2 | spec: zero serializer calls on an unchanged renewal; scenario `fullServerRenewals`; real-service measure with several tasks |
| 15 | Gate waking through `tasks.spawn`; `closeSessions` returning on its own thread | E12, E4 | 23.3 | spec on the fake engine of `runApart.spec`; core suite role ending on `releaseAsync` without `runApart`; shutdown measure in layer 3 |
| 16 | Validator per migration step | S5 | 24.1 | spec: second of three steps fails, named, record untouched; scenario `failingMigration` |
| 17 | Record migrations | S6 | 24.2 | specs: rename, merge, split; lowered total refused; older server refuses; scenario `sliceRenamedDuringRollout` |
| 18 | `playerText` module | E11 | 25 | case `filterAbsentAuthor` first; specs: raw text stored, failure shows nothing, cache per viewer |
| 19 | Native alerts named in `getting-started.md` | X3 | 26 | a native alert received on a test webhook during the trial |
| 20 | Studio multiplayer layer on the second PC | section 8 | 26 | its first run: join, leave, close with players, teleport tried |
| 21 | Shadow mode and the gradual switch | section 8 | 26 | the first game adopted runs in shadow mode with zero unexplained differences before the switch |
| 22 | Section 0 kept in step: the buffer form rule in `encodeBufferJson`, `ZSTD_LEVEL = 1` | S4, E7 | 22 | spec per measured size of run gh-46513061746-1 |
| 23 | `allow` and `applied` public, through `safeCall` and the yield check; a page on writing a small module | A14 | 11.1 | spec: a refusing hook leaves the slice unchanged; `applied` carries what moved |
| 24 | `testing.checkDeclarations`: every slice and operation of a game on a test instance; slice keys refused when they name a module's zone | A15 | 9 | spec: each collision named with both declarations |
| 25 | `report.log(event)` with levels and fields, `debug` switched on live, every protocol step logged | X7 | 26 | spec: each step's event and fields; nothing at `debug` when off |
| 26 | Small game plugins on the public hooks, each a package of its own like the modules (row 41); the first, `rateLimit`, moved from `plugins/` to `modules/rateLimit` on 2026-12-02 | A14 | 11.1 | layout and one plugin (rate limit) with its spec |
| 27 | A Claude skill `kura` for the owner's games: declare a slice, write a named operation, turn a module on, add the declaration check | 8 | 26 | written at adoption in the first game |

### 27.1 Work for version 8

The numbers go on from the table above, and each item can be a mission of its own; the order
follows what depends on what (36 and 37 need 35, 38 needs 37). Built: item 28 (the view,
`src/core/view`), item 29 (the Studio storage fallback, `src/core/services/chooseStorage.luau`),
item 30 (update steps in `applyAll`), and items 34 to 37, as
[29.3.1](#2931-as-built-and-the-members-of-a-world) says, with the members of a world beside them.
Of item 33 the case `storePerPlayer` is written and not yet run on the real service, and
`erasureTemplates` is not written; item 31 is built as [33.3](#333-times-on-the-services-clock-what-is-built-and-the-choices-it-made) says; item 38 is not built.

| # | Work | Requirement | Design | Proved by |
|---|---|---|---|---|
| 28 | `viewAsync`: `viewRecord` (one read, decode on a copy, freeze), the view cache and its gate per record, the per-server share of the read budget | A17 | 29.1 | specs: held record marked held, no `UpdateAsync`, one request for two calls in flight, none within the cache time, memory when held here, the four refusals; scenario `viewWhileHeld` with its three invariants, 40 seeds; a role of the core suite on real servers |
| 29 | `createMemoryStores` in `core/services`, `chooseStorage` with its probe, the option `storage`, `storage()`, the warning and the log event | A18 | 29.2 | specs on the fake engine: the five cases of A18; `entryGraph.spec` still finds no file of `testing/` behind the main entry; layer 3 on an experience with API access off; case `studioWithoutAccess` |
| 30 | Update steps: `edit`, the tagged `Step` union, `applySteps` running both kinds on one trial state | A19, A1 | 29.4 | specs of A19; analysis under both solvers of a match on `step.kind` ended by `exhaustiveMatch`; the sweep with mixed steps. **Built**: `applySteps.spec`, `planStep`, the `kura` adapter (29.4) |
| 31 | `meta.clock`, the flag `written.owner`, the fold in every transform, the time away in `info`, the bench invariant on the time away | A20 | 29.5, 33.3 | specs of A20; scenario `awayTimeSkewedClocks`, 40 seeds; case `keyInfoInTransform` on the real service before a game relies on it; mutation: a fold that copies the stamp of a third-party write is caught. **Built** (33.3): the specs, 10 seeds, the mutation caught; 40 seeds and the real service to come |
| 32 | `unknownSlices`, `unknownFields`, `findUnknownKeys`, the reason `UnknownKeys`, the refusal before the lock | A21 | 29.6 | specs of A21; a fixture game matching every reason still passes analysis under both solvers. **Built** (`findUnknownKeys.spec`, `matchEveryReason`) |
| 33 | Conformance cases `storePerPlayer` (stores by the hundred, `ListKeysAsync` cost and delay) and `erasureTemplates` (dummy account on the test experience); their answers go to section 0 of the requirements | N6, N7 | 29.3 | the run ids in section 0; a refusal there selects the fallback naming of 29.3 before item 35 is built |
| 34 | `generateErasureTemplates`: key template of the profile, data store template of the player's store, per environment and data version of the manifest, counted against 100; the check of a game's declaration | N6 | 29.3 | generation spec: every key the bench writes for a player matches a template; over 100 refused; a key with a random part refused |
| 35 | The kinds `slot` and `member`: `Subject`, `buildName`, `parseName`, `nameRecord`, `recordName`, `locateRecord`, `idOf`, `subjectOf`, the declaration of kinds in the configuration, a period per kind | N7 | 29.3 | round trip of every subject; specs of N7; the scenarios of the core on a slot and on a member record; `fullServerRenewals` with two records per player |
| 36 | The index: the zone `meta.index`, `createRecordAsync`, `listRecords`, the completion of `creating` entries at the load of the profile | N8 | 29.3 | specs: creation stopped after each step; the bound; scenario `slotLifecycle`, 40 seeds |
| 37 | `deleteRecordAsync`: the `deleted` mark that fences, the removal, the completion of `deleting` entries; the repair tool over `ListKeysAsync`; erasure of a player with several records, by template and by webhook | N8, X5 | 29.3 | specs: deletion stopped after each step; refused with value in flight; a session that still held the record gets `NotOwned`; the erasure scenario with two slots and a member record |
| 38 | Transfers and transactions between the records of one player and with a world, by record name | N7, T1 to T4 | 29.3 | the transfer and transaction sweeps run again with a slot and a member record as participants |
| 39 | Dropped on 2026-12-02 by the owner (S7): no import from another library | S7 | 29.8 | none |
| 40 | `docs/reference/api.md`: the planned calls lose their mark as each lands; a recipe page for offline earnings, for a slot menu and for a visit | A17 to A21, N7, N8 | 29 | the docs build in strict mode |
| 41 | One package per module, installed from git with pesde (owner decision of 2026-12-02): `src/` is the core package `kura/kura`, which exports no module; each `modules/<name>/` is the package `kura/<name>` whose entry gives `create(store, ...)`, with its own `pesde.toml` and its declared dependencies (gifts on the inbox and the receipts, drops on the inbox); the root `pesde.toml` makes a workspace of them. A module reaches the core only through the entry of `Kura`, the store, `store.host` and `Kura.plugin` (the stored record and the generic helpers, public on purpose), through the link files `roblox_packages/<alias>.luau` that pesde writes on install and the repository holds for development | A7, A14 | 11.1 | `bench/packages/expectedLinks.spec`: the link files, no require leaves a package but through a declared link, the core requires no module; `src/entryGraph.spec`; an install from git of the core and two modules (requirements, section 0) |

## 28. Credits

Ideas only; no code of these projects is in this repository unless `THIRD-PARTY.md` says so. The
credits table of [`requirements.md`](requirements.md#credits) has the links and licenses.

| From | By | What this design takes |
|---|---|---|
| ProfileStore | MadStudio | The lock in the record; the purchase id in the profile (4, 11.2). The baseline. |
| Scribe | ericplane | Save outcomes; the awaited save for receipts; the outbox for gifts (8, 11.2, 11.3). |
| KeepBlox | XopoIII | A counter as the sign of life; takeover as a conditional write on what was observed; requests that name their target; the stamp against late writes; migrations with a way back (6, 7.5, 10). Its missing local expiry is why 7.3 exists. |
| DataForge | PepeElToro41 | Two phases with the future state beside the current one and a decision marker; immutable data (11.4, 9). |
| Ledger | XoifaiI | Named operations; an unresolved state that is observable; the decision that a later reader finishes (9, 8, 11.4). |
| DataKeep | noahrepublic | The release request in the key, seen by the holder's next save (7.5). |
| Geode | qvyra | `lastSession`, and the release that landed and raised recognised through it (8.2). The observations of the real service this design leans on: the cache seen by `UpdateAsync`, the fresh read before a retry, key info cleared by a transform that does not return it (6.5, 4.1). The erasure marker that stays in the key so a holder loses its session (11.9). Receipts kept in the record's meta, and a cursor saved with the data for deliveries (11.2, 11.3). A load refused, with nothing written, on newer or unreadable data (10). Its takeover of a live holder after 15 s and its wall-clock lease are what 7.5 avoids. |
| Nevermore's DataStore | Quenty | Shutdown waits for the exits in flight, through one exit path; a save never cancels a shutdown in progress (7.7). Save and release in one write, and a quick return that waits for the release in flight (6.2, 7.6). An error of the data store during a load is never taken for a held lock (7.5). The counter-example of the absent lock taken for one's own, which is why the epoch survives a release (6.2). |
| Silo | ratplier | The counter-example behind "abort first" (11.4). |
| Suphi's DataStore Module | 5uphi | The holder stops by itself, timed with `os.clock` (7.3). |
| DataStack | itzbbbbas | Refusal before the lock on an unknown migration; `failNext` (10, 2). |
| Branch | PraxPrix-Studios | Migrations on a copy adopted only if all succeed (10). |
| uright, DataStore2 | Kampfkarren | The slice declaration; one record per player; pure commits; `NotProcessedYet` when a grant cannot land (9, 11.2). |
| Skilift | | The immediate double run of an operation (20.1). |
| boyned's blog and its sources | | The replay check, raw player text filtered at display, a validator per migration step, yield detection, the native alerts as a first layer, renewal without rewriting, the checks of the stored form (20, 22, 23.2, 24, 25, 26). |
| Zombie Strike, HuskSync | | Teleport only once the save landed (23.1). |
| Immer | Michel Weststrate | Freezing in production; its drafts are what 19.2 turns down (19). |
| ree | Anime-Vanguards | The Studio probes of `JSONEncode` and `JSONDecode` behind 22 (read only, never run). |

## 29. Version 8: what games need

Version 8 of the requirements adds what games do and no risk had asked for. Of this section,
only 29.1 is built; its work is in [27.1](#271-work-for-version-8). Each part says what is added to
the record, to the protocol and to the API, what happens to the records that exist, and what the
bench and the real suite gain.

### 29.1 The view: reading a record with no session (A17)

```luau
export type View = {
    exists: boolean, -- false: the key is absent; `read` then answers nil, never a default
    held: boolean, -- another server holds the record: this is its last saved state
    read: <T>(slice: Slice<T>) -> T?, -- frozen
    times: Times?, -- 29.5, without the time away
}

viewAsync: (id: Id) -> Result<View> -- yields, unless this server holds the record
```

- **Protocol.** `viewRecord` makes one `GetAsync` through the services and nothing else. It then
  follows the load of sections 10 and 30.3 on a copy, through the same `prepareLoad`: `readRecord`,
  `NewerData` from the stored numbers (`meta.versions`, `meta.serializers`), `validateSerialized`, each
  slice decoded with the serializer entry its record names, the steps and moves above the stored
  versions in the sealed order, the check after decoding, the options of 29.6, `deepFreeze`. The
  declarations are sealed before the first view as before the first load (`sealOrRefuse` in
  `createViews`, outside the call that catches a raise). No step of it calls `UpdateAsync`, so a
  view can neither take a record, nor leave a release request, nor save a step. `Erased` and
  `Corrupt` are answered as a load answers them; a corrupt view is not quarantined and does not
  count for the breaker (it wrote nothing and sent nobody away).
- **A held record.** `held` is `meta.owner.sessionId ~= nil`. The value is what the holder last
  saved: its memory is ahead by at most `RENEW_PERIOD_SECONDS` plus a call, and the read may come
  from the cache, `CACHE_WINDOW_SECONDS` more (6.5). The inbox, the orders and a prepared
  transaction are not applied: a view shows the owned data as stored.
- **A record held here.** `context.held[id]` is answered first, from memory, with `held = false`
  and no request.
- **Why a view decides nothing.** It is the cancel side of P7 with no fresh read behind it: an
  opinion about the cache. `View` therefore has no way to write, and `host` gives modules no view
  either; a module that needs the truth of another record deposits in its inbox (11.3).
- **Cache.** `context.views`, by record name: the `Result` and the local time it was read
  (`elapsedSince`). An entry younger than `VIEW_CACHE_SECONDS` is answered with no request; the
  oldest entry leaves when `VIEW_CACHE_ENTRIES` is passed; calls in flight for one record wait on
  one gate (`createGate`, woken through the scheduler, E12). A failed read is not kept.
- **Budget.** A view costs one `GetAsync` request and no write (section 0 of the requirements).
  Before it sends, `viewRecord` reads the `GetAsync` budget through the services: under
  `VIEW_BUDGET_FLOOR` requests left, or past `VIEW_READS_PER_MINUTE` on this server, it answers
  `Limited` at once. The floor is what the polls of a waiting load need (7.5), so views give way
  to loads and never the reverse.

| Constant (`ViewFormat`) | Start | Why |
|---|---|---|
| `VIEW_CACHE_SECONDS` | 30 | A visit or a profile card reads the same record several times in a row; three renewal periods of staleness at most. |
| `VIEW_CACHE_ENTRIES` | 200 | A few views per player of a full server. |
| `VIEW_READS_PER_MINUTE` | 60 | Half of the 120 requests a server with no player starts with; the bench sets it. |
| `VIEW_BUDGET_FLOOR` | 30 | About the fresh reads of two loads waiting for a takeover (7.5). |

**Existing records**: nothing changes in them. **Bench**: the adapter gains `view(server, id)`;
scenario `viewWhileHeld` (servers that hold, change and release records while others view them,
under the failures of the core) with three invariants: no write request on a key by a server
that only viewed it; every view equals a state the key held at most
`RENEW_PERIOD_SECONDS + CACHE_WINDOW_SECONDS + VIEW_CACHE_SECONDS` before; no load ends later
than in the same seed without views. **Real suite**: one role of the core suite views a record
another task holds, and reads `held = true` and the value of the last `Saved`.

**As built** (item 28, `src/core/view`). `createViews` makes `viewAsync`; `readView` is the
`viewRecord` above, `decodeView` its pure part, `viewRefusal` the budget, `viewHeld` the record held
here. Where it differs from the text above, and why:

- **The read is `getFresh`** (`GetAsync` with `UseCache = false`), the one read port the core
  has, and not a read the cache may answer. It costs the same request; it only makes the view
  fresher, so the bound above still holds. The fake models that such a read refills the cache of
  the server as any read does (6.5): a load that follows on the same server confirms on a fresh
  read before it ends anything, as every load does.
- **Names.** The constants are `ViewFormat.SECONDS`, `ENTRIES`, `READS_PER_MINUTE` and
  `BUDGET_FLOOR`; the first three are the defaults of the options `viewSeconds`, `viewEntries` and
  `viewReadsPerMinute` of the instance (requirements, Control). The cache is the state of the
  closure of `createViews`, not a field of the context, and the oldest read leaves first.
- **What a view answers.** A read that raised or timed out answers the new reason `ReadFailed`
  and is not kept; a throttle code on it also pauses the views of the instance, 5 s for a code of
  the server and 20 s for one of the experience, as the writes that can wait (23.4). A refusal of
  the record (`NewerData`, `Corrupt`, `Erased`, `MigrationFailed`, `OtherMode`, `Yielded`) is an
  answer of the key and is kept like a view. A view during the shutdown answers `Closing`. The
  floor is checked as the server budget of the writes is: a view leaves only when at least
  `BUDGET_FLOOR` requests stay after it.
- **A record held here** is answered from memory; a slice whose freeze a live game turned off is
  copied and frozen first, so the view never shares a value the session may change in place.
- **Not built.** `times` (29.5): the owner made the times of A20 a module for later.
- **The third invariant of the bench** is not a second run of the seed without views: views draw
  on the random sources of the fake (the latency of each call), so the two runs would not be the
  same run. It is what makes a load late instead: on a server whose library views, no `GetAsync`
  request waits in the queue of the server's budget (the fake records each wait), so no read of a
  load waits behind a view. The first invariant is judged on the records nobody loads (290 of the
  scenario's keys): a played record is written by its holders and by the modules of the others,
  which P1 judges.
- **Proofs.** Specs `src/core/view/createViews.spec.luau` and `decodeView.spec.luau` (14 tests,
  each rule failing when its code is taken out, eleven such mutations); `checkViews.spec.luau`
  for the checker; the case `view.read` of the completion suite under both solvers. Scenario
  `viewWhileHeld`, 40 seeds, `--jobs 4` (2026-12-01): no A17 breach on `kura` (967 loads,
  none failed; the only breach is T6, a record left prepared for a transaction at rest, seeds 1
  16 29, as in the other scenarios of the core) nor on `kura-unlocked`; in seed 1, 240
  views of 3,281 were refused `Limited` at the floor and no read waited in a queue. With the floor
  taken out, reads of the viewing server wait 7 s in its queue and the scenario fails; with `held`
  forced false, or views kept for ever, it fails on the state shown; with a view that writes, on
  the write. Role `view` of the core suite: passes on simulated servers, and fails with `held`
  forced false or with nothing kept; not run on real servers yet.

### 29.2 Studio without API access (A18)

Mission 45 ran the Studio layer on memory stores built inside its test place, because the CI
experience refuses API access in Studio. The library takes that over, so every game gets it.

- **`createMemoryStores`**, in `core/services`: the data store port of section 3 over tables,
  with the compare-and-set of `UpdateAsync`, key info stamped from the injected clock, and
  nothing else: no cache, no throttle, no fault. The memory world of `testing/` keeps its own
  fake with the faults; `entryGraph.spec` keeps proving the main entry loads no file of it.
- **`chooseStorage`**, called once by `createStore` before the manifest check (11.7):

```luau
export type StorageChoice = "roblox" | "memory"
export type StorageOption = "auto" | "roblox" | "memory"

chooseStorage: (services: Services, option: StorageOption) -> StorageChoice -- yields once
```

  With `auto` on a server where `server.isStudio` is false it answers `roblox` without a
  request. In Studio it reads one fixed key of the manifest store; the read raising one of the
  texts of `StorageFormat.NO_ACCESS_PATTERNS` selects `memory`; a success, a throttle code, a
  timeout or any other error selects `roblox` (an outage in Studio is still an outage, P5). The
  patterns are filled from the conformance case `studioWithoutAccess`, never guessed: until its
  first run the list is empty and only `storage = "memory"` selects the fallback.
- **One choice for the server.** The instance wraps the data store port once with the choice;
  nothing looks at it again, so a record is never read from one storage and written to the other.
  `storage = "memory"` on a live server raises at creation.
- **Announced.** One `report.warn` (the cause, and that the data lasts until this server stops),
  a `LogEvent` of the new step `storage` at the level `info`, and `store.storage()`, which a
  game can show in its own debug overlay. Names are built as usual, with the environment
  `studio`, so N3 holds whatever the storage.

**Existing records**: untouched; the memory stores start empty at every server start. **Bench**:
specs only, on `createFakeEngine`. **Real suite**: layer 3 runs the Studio scenarios on an
experience with API access off and expects the announcement; the case records the error texts
in section 0 of the requirements.

#### 29.2.1 As built

`src/core/services`: `StorageFormat`, `noAccessCause`, `chooseStorage`, `createMemoryStores`,
`announceStorage` and `createStoragePort`, with three specs. Where it differs from the design
above, and why:

- **`createStore` does not yield.** `createStoragePort` starts the probe in a thread of its
  own when the instance is made, and every call of the port waits for the answer (a gate), so the
  probe still comes before any load, the manifest check included. Until it answers,
  `storage()` says `"probing"`; `StorageState` is `"probing" | "roblox" | "memory"`.
- **No store of Roblox is asked for before the probe answers.** `get` hands out a store that
  waits for the choice: in a place never published, `GetDataStore` itself raises.
- **The patterns are not empty.** The read text with API access off is measured (section 0,
  2026-12-01), and so is the write text. The text of a place never published is the documented
  one, matched on `publish this place`, and marked not measured in section 0 until the case
  `studioWithoutAccess` runs.
- **The memory stores belong to the server.** The first instance that chooses memory puts them in
  `services.memoryStores`, which every later instance over the same services uses, as
  `services.writes` is shared for the budget. Over the real engine both are made once per engine
  (`serverShareOf`, keyed weakly by the DataModel), so instances that each built their services
  still share them: the one table of the library kept across calls.
- **"Live" is the environment of `readEnvironment`.** `memory` raises only on a live server; the
  test world (the memory world, the bench) may ask for it. `auto` probes only where
  `server.isStudio` is true, the fake engine of the Studio layer included, where the read answers
  and the choice is `roblox`.

**Lack of access is not retried** (2026-12-02, run m116). Retried as an outage, a refused call
held a player 96 s and then answered `Timeout`. `createNoAccessCheck`, one per instance, takes
the message of a call that raised and, in Studio only, answers the cause of a
`StorageFormat.NO_ACCESS` text and warns once with the fix. `acquireRecord` then stops with
`ReadFailed` and the cause as detail (`loadAsync` and `waitForLoad` carry it, `bindPlayers`
kicks with `loadFailed`), and `checkManifest` answers `Unchecked` without a retry.

### 29.3 Several records per player: slots and member records (N7, N8, N6)

**Removed 03/12 by the owner**: a player has one record, the profile; slots, member records,
`kinds`, the index and the members of a world are gone from the code (N7, N8). This section and
29.3.1 are history.

**The question.** A save slot is "player × slot name"; a player's record inside a world is
"player × world id". Both are a second record of a player, so they get one design. What decides
it is erasure (section 0 of the requirements): a key template is a static string around
`{UserId}`, an experience has 100 templates, and no template has a wildcard. A key
`u<userId>.w<worldId>` in one store could never be named, since world ids are open. A **data
store template** can: it names every store whose name follows a pattern holding `{UserId}`.

**Naming.** One store per player for everything of the player that is not the profile.

| Record | Subject | Store | Key | Name between records |
|---|---|---|---|---|
| Profile (unchanged) | `{ kind = "player", userId }` | `<storeName>` | `u<userId>` | `player/u<userId>` |
| World (unchanged) | `{ kind = "world", id }` | `<storeName>.world` | `w<id>` | `world/w<id>` |
| Slot | `{ kind = "slot", userId, slot }` | `<storeName>.own.u<userId>` | `s<slot>` | `slot/u<userId>.s<slot>` |
| Member | `{ kind = "member", userId, world }` | `<storeName>.own.u<userId>` | `w<world>` | `member/u<userId>.w<world>` |

- `.t<tester>` comes before `.u<userId>` in the store name, which keeps the
  user id last; the 50 characters of a store name are checked as today, and a game whose prefix
  leaves no room is refused at creation, not at the first slot.
- `slot` and `world` follow `PART_PATTERN`. A slot name is the game's (`"1"`, `"creative"`).
- `Subject` gains the two members; `buildName` and `parseName` stay the only code that writes
  or reads a user id in a name (N1). `Id` stays `number | string`: a number is a profile, a
  plain string a world, as today, and **a string holding `/` is a name between records**, which
  `PART_PATTERN` forbids in a world id, so no existing id changes meaning.
  `idOf(subject)` and `subjectOf(id)` are the public pair; `nameRecord` goes through
  `locateRecord` for such an id.
- **Erasure templates** (`generateErasureTemplates`): per store name of the
  manifest (N5), one key template `{ data_store_name = "<storeName>", key_pattern =
  "u{UserId}" }` and one data store template `{ data_store_pattern = "<storeName>.own.u{UserId}" }`,
  plus the key templates of the modules that keep a key per player. Two per name of the
  manifest: fifty names fit in the limit.
- **Fallback, if the conformance cases of item 33 refuse a store per player** (a limit on the
  number of stores, a listing too slow to repair with, a data store template that does not match
  this shape): slots move to keys `u<userId>.s<slot>` of one store `<game>.slot.<env>.v<n>`, with
  one key template per slot of a declared closed list, and member records to keys
  `u<userId>.w<world>` of one store, erased through the index on the webhook path only. The
  subjects, the ids and the API do not change, which is why the store is decided in `buildName`
  alone.

**Kinds are declared.** The configuration lists the kinds a game uses; an id of another kind is
refused at the call.

```luau
kinds = {
    slot = { maxSlots = 5, renewPeriodSeconds = 10 },
    member = { maxRecords = 50 },
}
```

A kind takes the slices the game declares for it: `slice({ key, default, kind = "slot" })`, the
profile when `kind` is absent. One instance, one registry; `read`, `update` and `apply` answer
the reason `WrongKind` for a slice of another kind than the record's.

**A session per record.** `context.held` is already indexed by id, and a session knows nothing
of what its record is: a slot or a member record goes through `loadSession`, the three writes of
section 6 and the protocol of section 7 unchanged, with `userIds = { userId }` in its key info.
What changes:

- **Choosing at load.** `bindPlayers` loads the profile, as today. The game then calls
  `loadAsync(idOf({ kind = "slot", userId, slot }))` when the player has chosen, and
  `releaseAsync` when the player leaves that slot. `loadAsync` of a slot or member record
  answers `NotLoaded` when this server does not hold the profile of its player, and `NotListed`
  when the index has no `ready` entry for it; the load mode `quiet` (a tool) skips both checks.
- **Leaving.** The release of a profile first releases the player's other records held here,
  in parallel, inside the same bound (7.7); `teleportAsync` saves and releases all of them and
  sends only when every write is `Saved` (23.1).
- **Budget.** Each record held renews at its period. `RENEW_BUDGET_SHARE` is checked against the
  sum for a player: with the profile at 10 s, a second record at 10 s doubles the 6.7 writes a
  minute and passes a third of the 20 a player brings. The start value for the other kinds is
  therefore **30 s, with a lease of 90 s** for those kinds (the same ratios as 5.1), 2.2 writes
  a minute more per record; a crash then loses up to 30 s of what the slot holds. A game whose
  slot holds its value sets the period back to 10 and accepts the share. The bench decides.

**The index (N8).** An owner zone of the profile, absent when the game declares no kind:

```luau
export type IndexEntry = { state: "creating" | "ready" | "deleting", order: number }
-- meta.index: { [string]: IndexEntry }, by key in the player's store: "s2", "wplot-17"
```

| Call | Steps, each of which can be made again |
|---|---|
| `createRecordAsync(id)` | 1. In the profile: entry `creating`, refused past the bound of the kind (`TooMany`), then a save that must answer `Saved`. 2. `loadSession` of the record: write 1 creates the key. 3. Entry `ready`, written by the next save of the profile. Answers the session. |
| `listRecords(userId)` | No request: the entries of the index of the profile held here, with their subject and state. |
| `deleteRecordAsync(id)` | 0. Refused (`Busy`) when the record has an outbox entry or a transaction. 1. Entry `deleting`, saved. 2. The record's session (held here, or taken by a quiet load; `Held` when another server lives on it) writes `meta.deleted` and releases in one write 2: `acquireTransform` and `saveTransform` refuse a deleted record as they refuse an erased one. 3. `RemoveAsync` of the key. 4. The entry leaves at the next save. |

- **After a crash.** The load of the profile reads the index. A `creating` entry: the key is
  read once; present, the entry becomes `ready`; absent, the entry is dropped (the game asks
  again). A `deleting` entry: steps 2 to 4 are run again by a task of the session; a key already
  absent is a success.
- **Why the entry first.** With the record first, a crash leaves a key no index names: found
  only by a listing. With the entry first, the worst is an entry with no key, which the load
  repairs with one read.
- **Repair tool.** `reconcileRecords` (a Lune tool, and a call for support): `ListKeysAsync` of
  the player's store against the index; a key with no entry is listed, never removed by itself.
- **Erasure (X5).** By templates: the profile and the store go, nothing is left. By the webhook:
  the tool marks and removes the profile as in 11.9, then lists the player's store and removes
  every key. A member record names its world, and the world record may name the player in its
  own slices: that is the game's data, reached by the extended erasure of X5.

**Transfers.** `Delivery.from` and `to` hold names between records, which now include the two
kinds; `locateRecord` places them. Moving coins from the profile to a slot is a transfer (T1) or,
both being held by one server, a transaction (T2).

**Existing records**: none moves. A game that turns a kind on gets an absent index, read as
empty. A game that already keeps a second record per player under its own key moves it with its
own code: the library has no import (29.8, dropped). **Bench**: the adapter's ids accept the new
kinds; `slotLifecycle` with the two invariants of N8; the core's scenarios run with a slot and with a member record in place of
the profile; `fullServerRenewals` with two records per player. **Real suite**: the conformance
cases `storePerPlayer` and `erasureTemplates`, and a role that creates, releases, lists and
deletes a slot across two servers.

#### 29.3.1 As built, and the members of a world

**Removed 03/12 by the owner** (history, see 29.3).

The code is in `src/core/naming` and `src/core/records`. What it adds to the plan above, and
where it differs:

- **The members of a world (the reverse index).** A game needs the list of every player who has
  data in a world, which the index of each profile cannot answer. The world record keeps it, in
  the owner zone `meta.members`: `{ [userId]: { state: "creating" | "ready", since } }`.
  `createRecordAsync` of a member record writes the player there **first**, as `creating`, and
  that save of the world must land before the profile's index is touched; the world must be held
  by this server (the server that runs it, T4), or the creation answers `NotLoaded`. A crash can
  then leave a member with no record, never a record its world does not list.
  `listMembers(worldId)` reads the zone with no request. The next load of the world finishes the
  `creating` members: a key present makes them `ready`; a key absent leaves them listed while a
  creation may still be on its way, and drops them once `MEMBER_STALE_SECONDS` (600) passed since
  `since`, the clock of the server that wrote it. A creation gives up before its load when
  `CREATE_DEADLINE_SECONDS` (60) passed since its first save, and a load ends within 90 s, so no
  key is written that late. A deletion removes the member when this server holds the world; a
  deletion run elsewhere, and an erasure by template, leave a member whose key is gone: the list
  is a superset of the players with a record, never a subset. A world-side prune (a read of each
  member's key) is left for later.
- **Both zones belong to a plug-in of the core**, `records`, registered when `kinds` is declared,
  so a game slice named `index` or `members` is refused there (A15). Only the holder writes them,
  so its merge keeps memory. The completion of a profile or a world starts in a task once the
  load has ended (`delay(0)`), so it never delays a load and finds the record held.
- **The deletion mark is the erasure mark of X5.** A deletion releases the record (or takes it
  from a holder that is gone with a quiet load, and answers `Held` when the holder lives), then
  writes `meta.erased` in one conditional write that cancels on a holder (`fenceRecord`), then
  removes the key. That is two writes where the plan had one, and the transforms of the session
  stay as they are: a fenced record refuses a load with `Erased` and a stale holder's save with
  `NotOwned`, as an erased one does.
- **Value on its way is read in the zones.** The plug-ins of the modules give no answer for "may
  this record go": a deletion refuses with `Busy` when a held record's slice is reserved
  (`changeRefusal`), or when its zones in memory or in the key hold an entry of
  `RecordsFormat.IN_FLIGHT_ZONES` (the outbox, the deposits, the parked ones, a transaction).
  The fence checks the key, so a record nobody holds is never loaded to be checked.
- **The period stays the profile's.** The lease is not written in the record: a taker reads its
  own `LEASE_SECONDS`, so a kind with a 30 s period and a 90 s lease would need every server of
  the game to agree on it, through a rollout too. Every record renews at 10 s. The cost, measured
  by `fullServerSlotRenewals` (seed 1): with a profile and a slot per player, the renewals of a
  full server take 36.6 % of the write budget of the experience instead of 26.0 %, past the 35 %
  of E10; the budget port keeps within the reserve by stretching each renewal to about 12.6 s
  (no throttle code), so a crash loses up to that much of a slot. A period per kind waits for
  the lease to be written in the record.
- **Slices per kind.** A slice with no `kind` is held by profiles and world records, as every
  slice was before version 8, so no world record changes; one with a kind only by that kind.
  `prepareLoad` fills only the slices of the record's kind; `update` and `apply` answer
  `WrongKind` for another.
- **Not built**: transfers and transactions with a slot or a member record as a participant run
  through the same names but are not swept yet (item 38); the webhook erasure of a player with
  several records (X5) still has no tool, only `reconcileRecords` to compare a listing with the
  index; the conformance case `erasureTemplates` is not written.

### 29.4 Plain updates in `applyAll` (A19)

```luau
export type OperationStep = { kind: "operation", id: Id, operation: string, args: unknown }
export type UpdateStep = { kind: "update", id: Id, slice: string, edit: (data: unknown) -> unknown }
export type Step = OperationStep | UpdateStep

edit: <T>(id: Id, slice: Slice<T>, edit: (data: T) -> T?) -> Step
```

`step` builds the first member and `edit` the second, so a game never writes the tag; the two
members have distinct shapes, which both solvers need to keep `kind` a literal. `applySteps`
already runs its steps on one trial state and commits it whole (`trySteps`, `commitSlice`); it
gains a branch on `step.kind`, ended by `exhaustiveMatch(step.kind)`: an update step calls
`runEdit` on the trial value of its slice, with `changeRefusal`, `askAllow`, `checkSlice` and the
total check of `update`. The results array holds, at each position, the operation's result or
the new value. `NamedStep` (transactions, `host.steps`) stays operations only.

**Built** (item 30), with these choices:

- `planStep` holds the branch on `step.kind`: it turns either kind into what `runStep` runs, the
  operation's `run` or the edit wrapped as a run with no arguments, as `runEdit` wraps it. Both
  kinds then go through `runOperation`, so an update step is measured, frozen and checked
  (`checkSlice`, `recordRefusal`) exactly as an operation is, in the one `callGame` of its step.
- The total check of `update` is taken on the whole change, not per step: `findEditLowered` adds
  the differences of the update steps by total, and counts a unique item they drop only when no
  step of the change brings it back. An item an editProfile moves from the inventory to the bank
  has not left. What they lower goes to `reportLowered`, shared with `update`: it raises with
  `strictUpdates` (Studio and tests) before anything is kept, and is counted and warned of in
  production.
- The deltas of the update steps join those of the operations in the flow of the whole change,
  so a change that lets value out through an update step in production still needs value free to
  move (`moveRefusal`, `NotConfirmed`), as an operation does.
- An update step asks `allow` with no operation and no arguments, as `update` does, produces no
  `applied` event, and is logged for the replay check as an `edit` entry.
- `changed` fires once per slice, from its value before the first step to its value after the
  last, with the name of the last step that changed it (nil when that was an update). This holds
  for operations too: two steps on one slice used to tell it twice.
- The transactions module takes `OperationStep`, not `Step`, so a trade cannot carry an edit.

The owner's voxel engine keeps an `editProfile` facade over its 70 to 215 call sites per game
that change several fields in place: it becomes one `applyAll` of update steps, one per slice
touched, with no operation to name before the game is ready to name them.

**Existing records**: no change. **Bench**: the `kura` adapter draws a share of its
changes as mixed steps.

### 29.5 Times on the service's clock (A20)

Built on 2026-12-02; [33.3](#333-times-on-the-services-clock-what-is-built-and-the-choices-it-made)
says what the build changed: no `timesOf`, the times in `info`, and the quiet load.

```luau
-- RecordTypes
export type Clock = {
    created: number?, -- seconds; read from CreatedTime
    ownerWrite: number?, -- seconds; the service's stamp of the last owner write folded
    sessions: number,
}
export type Written = { build: string, server: string, place: number, at: number, owner: boolean? }

-- KuraTypes
export type Times = {
    created: number, -- seconds since the epoch, by the service
    lastOwnerWrite: number?,
    loaded: number?, -- the stamp of this session's acquiring write
    awaySeconds: number?, -- nil when the record cannot say
    sessions: number,
}

timesOf: (id: Id) -> Times? -- no yield; nil when no session is held
```

- **The fold.** A transform is given the key info of the value it works on: `UpdatedTime` is the
  service's stamp of the write that produced that value. Every transform of the library (the
  three writes of section 6, and the tools) starts with `foldClock`: when the stored
  `written.owner` is true, `clock.ownerWrite = info.UpdatedTime / 1000`; otherwise the clock is
  carried. Write 2 then stamps `written.owner = true`,
  every other write `false`. The stamp of an owner write thus enters the record at the next
  write, whoever makes it, and a write of a third party (a deposit while the player is away)
  never passes for the owner's.
- **Sessions.** `acquireTransform` adds one to `clock.sessions` when the load is not `quiet`.
  It is part of the complete state of write 1, so a copy of that write changes nothing (E2), and
  an acquisition adopted through `lastSession` (8.2) writes nothing more.
- **The time away.** After write 1, the session has two numbers of the service: `ownerWrite`
  as its own transform folded it, and the `UpdatedTime` of the key info write 1 returned.
  `awaySeconds` is their difference, floored at 0, and nil when `clock` is absent, when
  `ownerWrite` is nil: a first session, or a record no owner write was ever folded into.
- **How wrong it can be.** A write of a third party made by an outside tool that stamps no
  `owner` hides nothing, and the stamp of the release before it stays; a crash leaves the last
  renewal that landed as the last owner write, at most one renewal period early. The time away is therefore over by one renewal period at
  most, and never under, except where a foreign tool stamps `written.owner = true`, which only
  shortens it.
- **Never a server's clock.** `written.at` stays what it was, a date for people. The bench
  checks that nothing reads it.

**Existing records** have no `clock`: `created` is answered from `CreatedTime`, `sessions` counts
from the first load under version 8, and the first time away is nil; the game's code for "no time
away" is the code of a first visit. `RecordFormat.FORMAT` stays 1: an older build keeps the zone
it does not know. **Bench**: the fake stamps `CreatedTime` and `UpdatedTime` from its own clock,
apart from every server's; scenario `awayTimeSkewedClocks` (servers an hour apart, crashes,
deposits while away) with the invariant: a time away is never under the true gap between the
last owner write and the acquisition, and over it by one renewal period at most. **Real suite**:
the case `keyInfoInTransform`, three rounds as `staleCacheCommit`; a round where the key info
does not match the value closes the feature until 6.5 has an answer for it.

### 29.6 Refusing unknown slices (A21)

`findUnknownKeys(record, registry, kind) -> { slice: string }?` is pure. It runs in `prepareLoad`
after the migrations, on the copy, and only with `unknownSlices = "refuse"`: it answers the first
key of `record.data` that no declared slice of the record's kind has, in the order of the sorted
keys.

`prepareLoad` already runs before write 1 on the value read by `refuseAcquire`, which is where an
unknown migration refuses (10): the new refusal sits beside it, with the reason `UnknownKeys` and
a `detail` that names the slice. Nothing is written, not even a release request. `bindPlayers`
sends the player away with its message for a failed load; the breaker of I4 counts it. A view
(29.1) runs the same check.

**Built** (2026-12-02, item 32). The choices made:

- The option is `unknownSlices` (instance), `"keep" | "refuse"` (`ControlTypes.UnknownKeys`); the
  registry carries it.
- A slice not held by the kind of the record counts as unknown for that record. A retired slice,
  which a move reads, is declared: not unknown. The zones of the modules are not in `record.data`.
- The reason `UnknownKeys` is in `ResultTypes.Reason`, and the reasons page and the example
  `adviceFor` class it as `operator`. A view answers it too: `decodeView` runs `prepareLoad`.
- `Testing.checkMigrations` takes `unknownSlices`: an old sample that holds a slice the build no
  longer declares fails as a refused load `(UnknownKeys)`, naming the file, the sample and the
  slice.

**The field part was removed by the owner on 2026-12-02.** The first build also had
`unknownFields = "refuse"` (instance or slice) and a slice field `optional = { "lastDaily",
"pet.nickname" }` that told it which fields the default cannot hold. Both restated, in strings no
tool checks, what the Luau type already says; types are erased at run time, so nothing could warn a
game that forgot a name, and a nested record became a dotted path. The validator does it typed: a
game that wants one slice closed gives it a strict `validate`, which already refuses a load as
`Corrupt` or `MigrationFailed` and never resets (`finishSlice`). The recipe "A strict shape for a
slice" (`docs/guides/recipes.md`, fixture `recipes/strictShape`) writes one by hand for a slice
with an optional field and a nested record; a game may use `t.strictInterface` from the `t`
library instead, which the repository does not run. Removed with it: `checkOptional`, the field
search of `findUnknownKeys`, the `fields` option of `Testing.checkMigrations`. This keeps the core
and the options minimal, and nothing stored changes.

**Existing records**: untouched; `keep` is today's behaviour. **Bench**: specs only.

### 29.7 The `shared` mode after version 8 (P6)

Still deferred. What version 8 settles for it:

- **World state** is not `shared`: a world record is a `session` record of the server that runs
  the world. What several servers needed to write into a world key was the per-player part, and
  that is now the member record, owned by the session of its player (29.3).
- **A guild** is `shared`: members on many servers change it at once. It would be a new subject
  kind with its mode (18.2 lets a kind state its mode), named in its own store with no user id,
  so outside the erasure templates and on the webhook path. Its member list would be written as
  the index is (29.3): the intent in the player's own record first, then the shared key.
- **Reading** a guild member's data, or the farm of an absent player, is a view (29.1) and
  needs no shared key.
- Nothing of version 8 writes a key without an owner; the two halves of P6 (convergent data,
  data of value under a lease) are unchanged.

### 29.8 Import from another library (S7)

Dropped on 2026-12-02 by the owner: games adopting the library start from empty data stores,
and nothing imports a record from another library, ever. No module reads another library's
keys, and no adapter, import marker or rollout scenario is planned. The id S7 stays in the
requirements so that no later row takes it.

## 30. Serializer and migration lists

Version 9 of the requirements (S2 to S6, S8, S9), decided by the owner on 2026-12-01: the owner
reviewed this proposal on 2026-12-01 and accepted it with the answers of 30.11. **The three parts of
30.10 are built** (the record meta, the lists and the load, 30.12; moves, their order, the seal and
retired slices, 30.13; the testing API and the recipe page, 30.14), and so is the two-step
write pair of 30.5 (33.2). It replaces the serializer and migration bullets of section 10, section 24.2
(record migrations) and the serializers of Roblox datatypes in `modules/serializers`. What the owner decided, in short:

1. The library ships no serializer of a Roblox datatype. The ten (`vector2`, `vector3`, `cframe`,
   `color3`, `udim`, `udim2`, `enum`, `dateTime`, `numberRange`, `brickColor`) leave the public
   entry for a recipe page, "Serializers for Roblox types", with code a game copies and an adapter for
   an outside serializer. The library keeps the mechanism: the `serializer` field, `record`, `array`,
   `map`, `bytes`, and the optional `compact` form, versioned by its own byte.
2. A slice's serializer is a list: the position is the version, the last entry is what saves write.
   A lone serializer is version 1. Append only: an entry is never edited, removed or reordered.
3. Each slice keeps its own list of migration steps in its feature; the record stores one small
   number per slice, never a list of names. Moves between slices are steps of the receiving
   slice, with `reads`; `label` is optional. Record migrations are removed.
4. A snapshot test photographs the stored form of every serializer entry, in the game's repository.
5. `checkMigrations` replays every past sample through the current build.

### 30.1 The record meta

The record format goes from 1 to 2. Two maps replace `meta.migrations`:

```luau
-- core/record/RecordTypes.luau, the fields of Meta that change
export type Meta = {
    -- ...the fields of section 4.1, without `migrations`...
    -- The migration version of each slice: how many of its steps its stored value has been
    -- through. Absent means 0. A retired slice keeps one more than its list, with no data (30.3).
    versions: { [string]: number }?,
    -- The serializer version of each slice: the entry of its list that encoded the stored form.
    -- Absent means 0, a slice stored as it is.
    serializers: { [string]: number }?,
}
```

A record of a game with an inventory at its third step, a wallet at its first, and a home slice
encoded by the second entry of its serializer list:

```luau
meta = {
    versions = { inventory = 3, wallet = 1 },
    serializers = { home = 2 },
    -- owner, lastSession, written... unchanged
}
```

**Two numbers per slice, not one.** A combined number would be one counter that moves when
either list grows, and the library would need a table from that counter to a serializer entry and a
migration step: a game would declare that table, or every migration would need a serializer entry
and every serializer entry a migration. The two lists change for different reasons (a storage format
measured smaller, a shape the game changes), and a slice with no serializer, which is most slices,
then shows exactly the owner's form, `{ inventory = 2 }`, and no `serializers` at all. Both numbers
are omitted at 0, so a game with neither list pays nothing. A slice declared by another place of
the universe keeps its numbers as it keeps its data (S1). The unlocked mode (C3) writes the
numbers of the slices it writes, with them.

**Why the stored serializer always decodes the stored shape.** A serializer entry decodes into the shape
of the migration version it was written with. The two numbers stored for a slice always come
from one save of one build, which encoded its own shape with its own entry (or, while two steps
are pending, the pair of the previous build, 30.5): so the pair is one a build wrote, and the
entry of that pair decodes the shape of that pair. A serializer entry built from the slice's current
`default` (a `record` combinator over the default) changes when the default changes, which is an
edit of an entry: the recipe page builds each entry from a shape written in its own file, and
the snapshot test (30.8) fails on the edit.

### 30.2 Declaring

The public types, in `KuraTypes.luau`. No type function, no `read` modifier, strict under
both solvers (30.7).

```luau
-- Two pure functions with no Roblox API (S4).
export type Serializer<T> = { serialize: (value: T) -> unknown, deserialize: (stored: unknown) -> T }
-- An entry of a serializer list. `any`: each entry encodes and decodes the shape of its own version,
-- and a Luau list cannot give each of its elements its own type.
export type AnySerializer = Serializer<any>

-- One step of a slice's migration list. Its position is its version.
export type Migration = {
    -- Optional; only a step that a move names needs one. Unique in its slice.
    label: string?,
    -- A plain step: the value at the version before, to the value at this version. Pure.
    -- any: the stored shape of an older build, which the game describes with its own type.
    up: ((old: any) -> unknown)?,
    -- A move (S6): `reads` names, for each source slice, a label of that slice; `move` is given
    -- this slice's value before the step (nil when the record did not hold the slice) and each
    -- source exactly after its labelled step (nil when the record did not hold it). Pure.
    reads: { [string]: string }?,
    -- any: the stored shape of an older build, which the game describes with its own type.
    move: ((old: any, sources: { [string]: any }) -> unknown)?,
    -- The way back for the two-step deployment (S3). Refused on a move and on the step after a
    -- label a move reads.
    -- any: the stored shape of this step's version, which the game describes with its own type.
    down: ((new: any) -> unknown)?,
    -- Checks this step's output before the next step runs (S5).
    validate: ((value: unknown) -> boolean)?,
    -- On a move only (S6): each function is given the sources and this slice, by key, before
    -- the move and after the steps that drop what moved, and counts the same value in both.
    totals: { [string]: (slices: { [string]: unknown }) -> number }?,
    loses: { [string]: boolean }?,
}

export type SliceDefinition<T> = {
    key: string,
    default: T,
    -- One serializer (version 1), or the list of every serializer this slice was ever written with,
    -- oldest first. Append only.
    serializer: (Serializer<T> | { AnySerializer })?,
    -- Append only.
    migrations: { Migration }?,
    -- ...studio, validate, maxBytes and the options of section 18, unchanged...
}

-- A slice that left the game: no default and no handle. It keeps what it takes to bring its
-- stored value to where its moves read it.
export type RetiredSliceDefinition = {
    key: string,
    serializer: (AnySerializer | { AnySerializer })?,
    migrations: { Migration }?,
}
```

`Store` gains `retiredSlice: (definition: RetiredSliceDefinition) -> ()` and
`schema: () -> { [string]: { serializer: number, version: number } }` (30.5), and loses
`recordMigration`; the type `RecordMigration` is removed. `up` and `move` are two fields and not
one `up` with a second parameter: LuauSolverV2 refuses a one-parameter function where the type
asks for two (measured on the probe of 30.7). A step has exactly one of them, checked at
declaration.

**What a step reads is typed by the game** (owner decision of 2026-12-02). The parameters of `up`,
`move`, `down` and `totals` are `any`, each with the comment the conventions ask for, so a game
writes its own type of the old format on them, `up = function(old: InventoryV1)`, and gets typed
fields, completion and an error on a misspelt field; a step with no annotation still analyses,
and the results stay `unknown`, which the library narrows as before (`validate` keeps `unknown`:
it is a check). This is sound for the same reason the slice type is: data at version k was
written by the game's own code of that version, with that type. Data that is not of the stated
shape makes the step raise, or its result is refused by a step's `validate` or the slice's, and
the load is refused with `MigrationFailed`, writing nothing (S2, S5). What the types do not check
is the chain, the output of step k as the input of step k + 1: a builder that typed it would need
a recursive generic type whose parameter changes at each step, which the old solver refuses and
LuauSolverV2 accepts without checking anything through it (requirements, section 0).
`Testing.checkMigrations` (30.8) covers the chain on samples. The old solver also takes an inline
list for the optional `migrations` from its first entry, so a list whose steps take different
types is declared as a local typed `{ Migration }`, which the guide shows.

**A slice with three serializer versions.** The live value does not change; only how it is stored
does. Each entry sits in the slice's serializer file, annotated `AnySerializer` (the old solver needs it,
30.7). `readVector3` is the game's narrowing helper from the recipe page.

```luau
-- features/home/homeSerializers.luau. Append only: an entry that wrote data is never changed.
local Kura = require(path.to.Kura)

-- 1: the spawn as a map, { x = 10, y = 5, z = 2 }.
local v1: Kura.AnySerializer = {
    serialize = function(home: { spawn: Vector3 }): unknown
        return { spawn = { x = home.spawn.X, y = home.spawn.Y, z = home.spawn.Z } }
    end,
    deserialize = function(stored: unknown): { spawn: Vector3 }
        return { spawn = readVector3(stored, "spawn", { "x", "y", "z" }) }
    end,
}
-- 2: the spawn as an array, { 10, 5, 2 }: about a third of the bytes.
local v2: Kura.AnySerializer = { serialize = ..., deserialize = ... }
-- 3: the spawn in whole centimetres, { 1000, 500, 200 }: no decimals in the JSON.
local v3: Kura.AnySerializer = { serialize = ..., deserialize = ... }

return { v1, v2, v3 }
```

```luau
type Home = { spawn: Vector3 }
local home = store.slice<<Home>>({
    key = "home",
    default = { spawn = Vector3.zero },
    serializer = require(script.homeSerializers),
})
```

A record written with entry 1 is decoded by `v1.deserialize` and written back by `v3.serialize`, with
`serializers.home = 3`. The slice names its type at the call (`slice<<Home>>`): the entries are
`AnySerializer`, so the default alone would not type it.

**A slice with three migration steps.** `asTable` is the game's narrowing helper; a step takes
`unknown`, as today.

```luau
local inventory = store.slice({
    key = "inventory",
    default = { items = {} },
    migrations = {
        -- 1: the items were a list of names, they are a map from id to item.
        { up = function(old) return { items = byId(asTable(old).items), gold = asTable(old).gold } end },
        -- 2: `gold` is called `coins`. The wallet's move reads the inventory right after this step.
        {
            label = "coinsRenamed",
            up = function(old)
                local value = table.clone(asTable(old))
                value.coins, value.gold = value.gold, nil
                return value
            end,
        },
        -- 3: the coins left for the wallet (its step 1).
        {
            up = function(old)
                local value = table.clone(asTable(old))
                value.coins = nil
                return value
            end,
        },
    },
})
```

**A move with `reads`.** The wallet is new in this build; its first step takes the coins.

```luau
local wallet = store.slice({
    key = "wallet",
    default = { coins = 0 },
    migrations = {
        {
            reads = { inventory = "coinsRenamed" },
            move = function(old, sources)
                local before = if old == nil then 0 else asTable(old).coins
                local inventory = sources.inventory
                local moved = if inventory == nil then 0 else asTable(inventory).coins or 0
                return { coins = before + moved }
            end,
            totals = {
                coins = function(slices)
                    return coinsOf(slices.inventory) + coinsOf(slices.wallet)
                end,
            },
        },
    },
})
```

Inventory step 3 and wallet step 1 are added in the same build, which is what makes the move
possible (30.4). A record stored at `{ inventory = 1 }` runs inventory step 2, then wallet
step 1 (the wallet is absent, so it starts before its move, with nil), then inventory step 3,
and is saved at `{ inventory = 3, wallet = 1 }`. A rename is a move from a retired slice:

```luau
store.retiredSlice({ key = "pets" })
local companions = store.slice({
    key = "companions",
    default = {},
    migrations = {
        { reads = { pets = "retired" }, move = function(_, sources) return sources.pets or {} end },
    },
})
```

**A refused declaration.** Each check of 30.6 raises in Studio and in `checkDeclarations`. Here
a cycle:

```luau
-- wallet step 1 reads the inventory after "coinsRenamed" (its step 2), and inventory step 2 reads
-- the wallet after "opened" (its step 1): each must run before the other.
store.slice({ key = "wallet", default = {}, migrations = {
    { label = "opened", reads = { inventory = "coinsRenamed" }, move = takeCoins },
    { up = addHistory },
} })
store.slice({ key = "inventory", default = {}, migrations = {
    { up = byId },
    { label = "coinsRenamed", reads = { wallet = "opened" }, move = takeBadges },
    { up = dropCoins },
} })
--> the moves between slices form a cycle: wallet step 1 ("opened") reads inventory after
--  step 2 ("coinsRenamed"), and inventory step 2 ("coinsRenamed") reads wallet after step 1
--  ("opened"). Move one of them to a later step.
```

### 30.3 The load order

`prepareLoad` stays one pure function inside write 1, on copies (section 10). For a record that
exists:

1. **Read the numbers.** For every slice the build declares, retired ones included, the stored
   serializer version and migration version (absent: 0). A number above its list refuses the load
   with `NewerData` before anything else, so before the lock (S3); for a retired slice the
   limit is one above its list, the number its removal stores. Slices the build does not
   declare are not looked at.
2. **Check the stored form** of every declared slice (`validateSerialized`, I6), as today.
3. **Decode** each slice the record holds with the serializer entry of its stored serializer version
   (none at version 0). A decoder that raises refuses with `Corrupt`, naming the slice and the
   entry.
4. **Run the steps** of every slice above its stored version, in the order of 30.4, each on the
   copy. A plain step gets the slice's value; a move gets it and a copy of each source as it
   stands after its labelled step. Each output is checked by the step's `validate` when it has
   one. A slice the record does not hold starts **before its first move**, with nil, so the
   steps before that move are skipped and the move runs; a slice with no move starts from its
   default at its last version and runs nothing (S2). A source the record does not hold is
   given as nil.
5. **Measure the moves** that declare `totals`, once the move and the steps after its labels
   have run (30.4).
6. **Fill, validate, encode again**, as today: fill from the default, the slice's `validate`,
   then what the next save would write through the last serializer entry, checked by `isStorable`.
7. **Retired slices** leave the data of the copy; `Prepared.removed` names them, and the next
   save removes their data and stores their number one above their list.

The result is all or nothing (S2): any failure refuses with `MigrationFailed` (a step, a move,
a total), `Corrupt` (a decode, a validator with no step run) or `Yielded` (A12), and nothing is
written. A record that does not exist (a new player) skips all of it: every slice from its
default (or its studio value) at its last version, every retired slice stored as its number
alone.

`Prepared` loses `migrations` and gains `versions` and `serializers`, the numbers the session will
write, so a save never computes them again.

### 30.4 Order across slices

The steps to run form a graph. A node is a step (s, i), the i-th step of slice s, for every i
above the stored version of s. The edges:

- **within a slice**: (s, i - 1) before (s, i);
- **a move** (t, k) with `reads = { [s] = label }`, where the label is step p of s:
  (s, p) before (t, k), so the source is at p when the move reads it; and (t, k) before
  (s, p + 1), so the step that drops what moved runs after the move. For a retired source, p is
  its last step and the removal plays the part of p + 1.

The order is a topological sort of that graph, with ties broken by the order the slices were
declared, then by step: the same record always runs the same steps in the same order, which the
replay of S9 relies on. **A cycle is refused at declaration**, on the graph of every step of
every slice (all stored versions 0): the graph of any load is a part of it, so a load never meets
one. A cycle needs moves in both directions between slices whose labels cross, as in the
refused example of 30.2; the message walks the cycle once.

**A move added too late.** A move (t, k) reading s after p needs, in every record, s at p or
below while t is below k. A record where s is past p and t below k cannot run it: s already
dropped what moved, without the move. This happens only if a build wrote s past p without the
move, so the rule for a game is: **add a move in the same build as the source step that drops
what it reads.** The declaration check enforces what it can see, that p is not the last step of
s (the step that drops must exist). The load refuses such a record with `MigrationFailed` ("the
move wallet step 1 reads inventory after step 2, and the record holds inventory at step 3: the
move was added after the inventory dropped what it reads"), and `checkMigrations` finds the case
first, from the versions each sample file records (30.8).

**Value.** A move that declares `totals` is measured on the slices it touches: before, its
sources at p and its slice at k - 1; after, its sources at p + 1 (a retired source: nil) and its
slice at k. The library takes the "before" values as the move runs and the "after" values once
the steps p + 1 have run, all within the one load. A total that changes refuses with
`MigrationFailed`, unless it went down and `loses` names it (S6). A move whose slice declares
totals must declare its own, as record migrations must today.

### 30.5 Saving, and the two-step deployment

With `rollout = "atOnce"` (the default), a save writes each slice with its last serializer entry and
at its last version: the numbers in `Prepared`.

With `rollout = "twoStep"` (it needs the switches module; the instance refuses the option
without it), a save writes each slice in its **write pair** (c, m):

- a build's **newest pair** for a slice is (the length of its serializer list, the length of its
  migration list);
- the tool that rolls a build out, once every server of the universe runs it, turns on one
  switch per slice for that build's newest pair, `schema.<slice>.serializer<c>.v<m>`
  (`schema.inventory.serializer0.v3`); `store.schema()` returns the pairs, so the tool needs no
  list of its own;
- a save writes the newest pair whose switch is on, among the pairs this build can write: a
  pair (c, m) with c at most the length of its serializer list, m at most the length of its
  migration list, and every step above m declaring `down`. When the build's own newest pair is
  on, or no pair of the slice was ever switched on, or no switched pair can be written, it
  writes its newest pair. So the first time a game turns `twoStep` on, the tool switches on the
  pairs of the build already live before the next build is published;
- writing the pair (c, m): the steps' `down` from the newest version back to m, on a copy, then
  the encode of serializer entry c, and the numbers c and m.

Only pairs a build wrote are ever switched on, so the stored serializer matches the stored shape
(30.1), and the previous build reads every record, a new player's included: a rollback loses
nothing. A move and the step after a label it reads cannot declare `down` (the way back would
need the other slice), so a slice that holds one writes its newest pair, and an older server
refuses those records with `NewerData` before the lock: the documented cost of a move during a
rollout. The switches of section 11.6 are read every `SWITCH_POLL_SECONDS` and closed when
stale, so a stale or unreadable store writes the older pair, which every build reads. The
`migration.<slice>/<name>` switches of 11.6 are replaced by these.

The session keeps the write pair of each slice with its stored form (E10): a renewal with
nothing changed writes the same bytes and numbers again; a switch that turns on makes the next
save encode the slice again.

### 30.6 Declaration checks and errors

`declareSlice` checks what one declaration shows: a `serializer` that is neither one serializer nor a list
of them, a step with both or neither of `up` and `move`, `reads` without `move`, `totals` on a
step that is not a move, a label used twice in the slice, the reserved label `"retired"`, a
`down` on a move. The rest needs every slice, so it runs once, when the declarations are
**sealed**: at the first load, the first view, `checkDeclarations` and `checkMigrations`. A
slice declared after the seal raises, as a total declared after a load does today
(`declareTotal`).

| Check | Message |
|---|---|
| `reads` names a slice that is not declared | `wallet step 1 reads "inventry", which is not a declared slice` |
| the label is not a step of that slice | `wallet step 1 reads inventory after "coinsRenamd", which is not a label of inventory` |
| the label is the source's last step | `wallet step 1 reads inventory after its last step "coinsRenamed": the step that drops what moved must come after it, in the same build` |
| a move reads its own slice | `wallet step 1 reads wallet itself` |
| a `down` on the step after a label a move reads | `inventory step 3 drops what wallet step 1 moves, and cannot declare a way back` |
| a cycle | the message of 30.2 |
| `totals` missing on a move into a slice with an amount among its valuables | `wallet step 1 moves into a slice that declares amounts, and declares no totals` |
| `rollout = "twoStep"` without the switches module | `rollout "twoStep" needs the switches module, which turns on the pairs a build writes` |

**Where a failure surfaces.** In Studio and in tests, the seal raises, naming the step and the
place it was declared (`site`, A15). On a live server the instance instead logs the error once
and refuses every load and view with `MigrationFailed` before any read, so no record is read, no
player gets a partial migration, and the breaker counts the refusals (I4); `bindPlayers` reports
it at the start. A game whose specs call `checkDeclarations` never reaches that point.

The reasons of a load do not change: `NewerData`, `MigrationFailed`, `Corrupt`, `Yielded`.

### 30.7 Typing under both solvers

Measured on 2026-12-01 with luau-lsp 1.70.1 (the repository pins 1.69.0) in analysis mode on a
probe file, strict, with the limits of `lune run analyze` (requirements, section 0):

- `serializer: (Serializer<T> | { AnySerializer })?` accepts one typed serializer, and the slice keeps its `T` from
  the default, and a list of entries each annotated `AnySerializer`, under both solvers.
- The **old solver refuses an inline list of entries of different shapes**, even where the
  expected type is `{ Serializer<any> }`: it takes the first entry's type for the list. Hence the
  annotation on each entry, which the recipe page shows. LuauSolverV2 accepts the inline list.
- **LuauSolverV2 refuses `(old: unknown) -> unknown` where `(old: unknown, sources: ...) ->
  unknown` is asked**, hence `up` and `move` as two fields.

The probe becomes the mark `serializer.list` of `solverFacts.luau` and cases of `lune run completion`
when the lists are built.

### 30.8 The testing API

Two functions of the testing entry, run by the game's Lune specs and its CI. The library never
touches a file itself: the game hands in its file and JSON functions (Lune's `fs` and `serde`),
so the testing entry still loads nothing of Lune.

```luau
-- testing/TestingTypes.luau
export type SnapshotFiles = {
    read: (path: string) -> string?, -- nil when the file does not exist
    write: (path: string, contents: string) -> (),
    list: (folder: string) -> { string },
}
export type Json = { serialize: (value: unknown) -> string, deserialize: (text: string) -> unknown }
export type SnapshotOptions = {
    declare: (store: KuraTypes.Store) -> (),
    folder: string, -- "snapshots", at the root of the game's repository
    files: SnapshotFiles,
    json: Json,
    -- Live values of the newest shape, by slice key, besides the default and the studio value.
    samples: { [string]: { unknown } }?,
    -- False in CI: a missing file then fails instead of being written.
    writeMissing: boolean,
}
export type CheckMigrationsOptions = {
    declare: (store: KuraTypes.Store) -> (),
    folder: string,
    files: SnapshotFiles,
    json: Json,
}
```

`Testing.snapshot(options)` and `Testing.checkMigrations(options)` raise one error that lists
every failure.

**The files**, in the game's repository, committed with the change that makes them:

```
snapshots/
  home/
    serializer1.json      the samples as entry 1 encoded them
    serializer2.json
    serializer3.json      the newest entry: written by the first run after it was added
    v0.json          the samples at migration version 0, as they were stored then
  inventory/
    v0.json
    v1.json
    v2.json
    v3.json          the newest version
  wallet/
    v0.json
    v1.json
```

```json
{
    "slice": "inventory",
    "version": 2,
    "serializer": 0,
    "others": { "wallet": { "version": 0, "serializer": 0 }, "home": { "version": 0, "serializer": 2 } },
    "stored": [ { "items": { "a1": { "kind": "sword" } }, "coins": 120 } ]
}
```

A `serializer<n>.json` holds `slice`, `serializer` and `stored`. A buffer in a stored form (the `bytes`
and `compact` serializers) is written as `{ "$buffer": "<base64>" }`, since a JSON encoder outside
Roblox has no form for one, and compared byte for byte.

**`snapshot`**, for each declared slice:

- **serializer entries** (S8): for the newest entry n, `serializer<n>.json` is written when missing, from
  the default, the studio value and the samples. For every `serializer<i>.json` there, entry i must
  exist (else "home: serializer2.json exists but the list has 1 entry: an entry was removed"), must
  decode each stored form without raising, and must encode the result into the same stored form
  (else "home entry 2 does not give back serializer2.json, sample 1, at spawn[2]: 5 then 5.5: an
  entry was edited, or two entries were swapped"). Entry n must also encode the samples into
  what `serializer<n>.json` holds, so an edit that keeps a round trip but changes the format fails.
- **migration versions** (S9): `v<m>.json` for the newest version m is written when missing,
  the samples encoded with the newest serializer entry, with the versions of the other slices
  (`others`). An older file is never touched again: it is the history.
- **Never overwritten.** A file that differs fails; the test never repairs it. Before release,
  where outdated data is wiped anyway, a developer who changes an entry deletes its file in the
  same commit, which the review sees.

A known limit: an old entry edited in its encode and its decode in a matching way (two
coordinates swapped in both) keeps a round trip on its file. `checkMigrations` then catches the
shape it decodes to only if the steps or the validator refuse it.

**`checkMigrations`**, for each `v<m>.json` of each slice, oldest first:

- assembles a record of format 2 from the file and, for each slice in `others`, the sample of
  the file at that version (the slice is absent when there is none), and runs the library's own
  `prepareLoad` on it, as a load would: the serializer entry of each stored version, then the missing
  steps and moves in the order of 30.4;
- checks that it is not refused, so that each slice passes its `validate`, and that encoding the
  result with the newest entries and decoding it again gives the same value;
- checks each move against the history: a file of the move's slice below the move's version
  whose `others` shows the source past the label is the late move of 30.4, reported with both
  file names;
- then loads a new player on the memory world, with the defaults and with the studio values,
  and checks the same round trip.

Every failure names the file and the sample. It runs in the game's specs and CI, never at a
Studio Play, where it would slow every start to find nothing a spec cannot find first.

A game spec:

```luau
-- specs/schema.spec.luau of a game
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Testing = require("../vendor/rbx-kura/src/testing")
local declareAll = require("../src/declareAll")

local files = {
    read = function(path: string): string?
        return if fs.isFile(path) then fs.readFile(path) else nil
    end,
    write = function(path: string, contents: string)
        fs.writeFile(path, contents)
    end,
    list = function(folder: string): { string }
        return if fs.isDir(folder) then fs.readDir(folder) else {}
    end,
}
local json = {
    encode = function(value: unknown): string
        return serde.encode("json", value, true)
    end,
    decode = function(text: string): unknown
        return serde.decode("json", text)
    end,
}
Testing.snapshot({
    declare = declareAll,
    folder = "snapshots",
    files = files,
    json = json,
    samples = { inventory = { { items = { a1 = { kind = "sword" } } } } },
    writeMissing = process.env.CI == nil,
})
Testing.checkMigrations({ declare = declareAll, folder = "snapshots", files = files, json = json })
```

### 30.9 Records of format 1

Records written by the current main store migration **names** (`meta.migrations`, entries
`"<slice>/<name>"` and `"<slice>/@<record migration>"`) and no serializer version. **The 0.x API may
simply break**: no game runs the library in production, and before release the rule is that
outdated data is wiped (requirements, "Core and modules"). The recommendation is to write no
conversion code: a build of format 2 refuses a record of format 1 as `Corrupt`, as `readRecord`
already refuses a lower format, and a game in development changes its store version (N5), which
the manifest reports. A build of format 1 refuses a record of format 2 as `NewerData`, before the
lock, as it does today.

If the owner wants the conversion instead, it is exact and runs once, in memory, at the top of
`prepareLoad`, and the next save writes format 2:

- **migration versions**: the label of each step that existed under format 1 is its old name
  (the game labels those steps so). For each slice s the build declares, `versions[s]` is the
  largest k such that steps 1 to k of s are all listed as `"s/<label>"`. A listed name that no
  label of s matches refuses with `NewerData`, as an unknown name does today; a listed step
  whose earlier step is not listed refuses with `Corrupt`.
- **record migrations**: an entry `"s/@<name>"` is listed under every slice the record migration
  touched. It counts as done for the move labelled `<name>` of the receiving slice, and for a
  slice it read and removed, as the number one above the list of that retired slice.
- **serializer versions**: `serializers[s] = 1` for every slice the build declares with a serializer (format 1
  had one serializer per slice, which is entry 1 of its list), absent otherwise.
- `meta.migrations` is dropped from the copy, and `format` becomes 2.

About 60 lines and a spec, for records that no released game holds: hence the recommendation.

### 30.10 What the implementation changes

Line counts are of the files today; the new ones are estimates.

| Part | Files | Change |
|---|---|---|
| Serializers of Roblox datatypes | `modules/serializers/{vector2,vector3,cframe,color3,udim,udim2,enum,dateTime,numberRange,brickColor}Serializer.luau` and their specs, `SerializerFormat.luau` | removed: 21 files, 861 lines. Their code moves to the recipe page, checked by a docs example spec |
| Serializers entry | `serializers.luau`, `serializers.spec.luau`, `SerializerTypes.luau` | the ten entries leave; `record`, `array`, `map`, `bytes`, `compact`, `plain` stay; `AnySerializer` moves to `KuraTypes` |
| Record migrations | `declareRecordMigration`, `runRecordMigrations`, `isUnknownMigration`, `migrationSlice`, their specs, `migrationNamespace.spec` | removed: 812 lines |
| Public types | `KuraTypes.luau`, `init.luau` | `Migration`, the serializer list, `RetiredSliceDefinition`, `retiredSlice`, `schema`; `RecordMigration` and `recordMigration` removed |
| Declaration | `declareSlice` (and spec), `SliceTypes`, `SliceFormat`, `declareTotal`, `createStore`, `createSliceHandle` | lists normalised, the checks of one declaration; new `declareRetired`, `sealDeclarations` (the checks of 30.6), `orderSteps` (graph, cycle, order), each with a spec: about 350 new lines |
| Load | `prepareLoad` (and spec), `runMigrations` becomes `runSteps` (and spec) | rewritten for 30.3 and 30.4, with moves and totals: about 400 lines, against 169 and 56 today |
| Record | `RecordTypes`, `RecordFormat` (format 2), `readRecord`, `writeRecord`, `createRecord`, `recordBytes.spec` | `versions` and `serializers` instead of `migrations`: about 80 lines |
| Save | `encodeSlices` (and spec), `saveTransform`, `saveUnlocked`, `saveSession`, `acquireTransform`, `SessionTypes` | the numbers written with each slice, `NewerData` from numbers; new `writePair` (30.5) with its spec: about 200 lines |
| Testing | `testing/init.luau`, `TestingTypes`, `checkGameCode`; new `snapshot`, `checkMigrations`, `assembleRecord`, `encodeSnapshot` (buffers) and their specs | about 600 new lines |
| Bench | `declareCoreSlice`, `readCoreStored`, `checkSchema`, the stories `failingMigration`, `rollbackAfterPartialMigration`, `sliceRenamedDuringRollout`, `completionCases`, `solverFacts` | moved to lists and moves: about 250 lines |
| Docs | `reference/api.md`, `reference/options.md`, `guides/troubleshooting.md` (and its example `renameSlice`), `concepts/order-of-execution.md`, `concepts/modules.md`, `getting-started.md`, `values.md`; new `guides/roblox-serializers.md`, the recipe page | |

In all, about 1,700 lines removed and 2,000 written or rewritten, specs included: two to three
missions of the size of batch 4, in this order: (1) the record meta, the lists and the load
without moves; (2) moves, their order and the seal; (3) the testing API and the recipe page. The
two-step write pair goes with (1) if `twoStep` is wanted at once, otherwise after (3).

### 30.11 Decisions on the open questions

The owner took every recommendation below on 2026-12-01.

1. **Default of `rollout`.** Decided: `atOnce` until a game is released, which loses nothing
   (an older server refuses, before the lock) and needs no switches module; the release
   checklist turns `twoStep` on with the switches module.
2. **Records of format 1.** Decided: no conversion; refuse them as `Corrupt` and change the
   store version (30.9).
3. **The value check on moves** (`totals`, `loses`). The decisions do not name it; S6 promises no
   loss and no double count, and only a measure proves it at load. Decided: keep it,
   optional, required when the receiving slice declares totals, as record migrations require it
   today.
4. **How a retired slice is read**: the reserved label `"retired"` (after its last step, before
   its removal), and a number kept one above its list so older builds refuse the record.
   Decided as written; letting `reads` name a version number instead goes against the
   decision that moves name labels.
5. **Snapshot files are never overwritten.** Decided as written: a deliberate change before
   release deletes the file in the same commit; an option that rewrites files would make the
   test pass on exactly the edit it exists to stop.

### 30.12 Part 1: what is built, and the choices it made

Built on 2026-12-01 (branch `feat/slice-lists`): the first row group of 30.10. Record format 2
(`RecordTypes`, `RecordFormat`, `readRecord`, `writeRecord`, `createRecord`), a format 1 record
refused as `Corrupt` (30.11, item 2); the serializer list (`serializerList`, `Entry.serializers`, `AnySerializer` in
`KuraTypes`); the migration list per slice (`runSteps`, `stepName`); `findNewerData`, which
both `prepareLoad` and the unlocked save ask; `prepareLoad` as 30.3 without its steps 4 (moves), 5
and 7; the `rollout` option with `atOnce` only. Record migrations are removed with their specs
(`declareRecordMigration`, `runRecordMigrations`, `isUnknownMigration`, `migrationSlice`,
`migrationNamespace.spec`): keeping them on format 2 would have meant a second numbering for them.

Points section 30 left open, each settled by the smallest choice consistent with it:

- **`Prepared.migrated`**, the keys of the slices whose steps the load ran, besides `versions` and
  `serializers`: the unlocked mode (C3) writes only the slices a session changed, and a slice the steps
  reshaped counts as changed before the first save, as a slice a migration reshaped did before.
- **The numbers go with the data they describe.** A save writes the numbers of each slice it
  writes, from `Prepared`, and keeps the stored numbers of every other slice (S1), in both modes.
  Zeros are dropped by `writeRecord`, and an empty map is not written. The numbers of a slice in
  `Prepared.removed` are left as they are: nothing sets `removed` until retired slices (part 2)
  decide what their number becomes.
- **A step with no `up` is refused at declaration** while moves are not built: `up` stays optional
  in `Migration`, as 30.2 types it, so part 2 adds `reads` and `move` without changing it. The
  checks of one declaration built now: a label that is not a non-empty string, a label used twice,
  the reserved label `"retired"`. An empty serializer list is "neither one serializer nor a list of them":
  a slice with no serializer omits the field.
- **`NewerData` looks at every declared slice**, whether or not the record holds its data, and at
  no other: a number of an undeclared slice is never read (S1).
- **A slice stored at serializer version 0 is taken as stored** by a build that declares serializers for it:
  absent means "stored as it is" (30.1), so no entry decodes it, and the next save writes it with
  the last entry.
- **The slice's validator after steps** names the last step of the list (`slice "coins" step 3
  ("addSpent"): the slice's validator refuses what it produced`), as it named the last migration
  before.
- **`rollout`** is the type `"atOnce"` alone; `"twoStep"` is refused as a value of the wrong kind
  until the write pair of 30.5 is built, which needs the switches module.
- **`checkGameCode`** runs the last serializer entry only: its samples are of the newest shape, which
  only the last entry writes. The older entries are the snapshot test's (30.8, part 3).
- **The bench**: `declareCoreSlice` labels each step with the migration name of the build, and runs
  `renameGame` as a plain step, as the libraries with no slices do, so `sliceRenamedDuringRollout`
  still runs on the core but moves nothing until part 2. The troubleshooting example
  `renameSlice` and the spec `createSliceHandle` "a total declared after a record migration" are
  removed with record migrations, and come back with moves.

### 30.13 Part 2: what is built, and the choices it made

Built on 2026-12-01 (branch `feat/slice-moves`): the second row group of 30.10. `Migration` gains
`reads`, `move`, `totals` and `loses`; `checkSteps` makes the checks of one declaration (both or
neither of `up` and `move`, `reads` without `move`, `totals` or `loses` off a move, a `loses` that
names no total, a `down` on a move, the labels of part 1); `declareRetired` and
`store.retiredSlice` declare a retired slice; `sealDeclarations` makes the checks of 30.6 that
need every slice and `orderSteps` the graph of 30.4; `runSteps` walks that order with moves and
their totals; `prepareLoad` decodes and steps retired slices and lists them in `removed`;
`store.schema()` answers the pairs of 30.5. The troubleshooting example `renameSlice` and the
spec "a total declared on a slice a move without totals writes" are back in their move form.

Points section 30 left open, each settled by the smallest choice consistent with it:

- **One order for every load.** The seal computes the topological order of the graph of every
  step of every slice once; a load runs the part of it above its stored versions. A sub-order of
  one topological order is a topological order of the subgraph, and the steps are pure, so any
  order the edges allow gives the same result; only which failure is named first could differ.
  Ties: the retired slices first, in the order they were declared, then the live ones, then by
  step.
- **Where the seal runs.** At the top of `loadSession`, before any read (and, since the merge
  with version 8, of a view in `createViews`), and in `prepareLoad`, which seals a registry built by hand (specs, the bench) and refuses
  with `MigrationFailed` on a failed seal. `checkDeclarations` loads one made-up player on its test
  instance, which seals. In Studio and the test world (`environment ~= "live"`) the seal raises;
  live, it calls `report.fail` once, counts `slices.unsealed` and every load answers
  `MigrationFailed`. A message names the place the receiving slice was declared, `(declared at
  <site>)`. A slice or a retired slice declared after the seal raises, as a total does.
- **A retired source is read after its last step** with the label `"retired"`, or after one of its
  own labels; the label check refuses `"retired"` on a live source. A retired slice may itself hold
  moves: they run like any other step.
- **A slice the record does not hold** starts before its first move only when that move has no
  source the record holds past its label. Otherwise it starts from its default at its last version
  and runs nothing, instead of refusing the record as a late move: in the unlocked mode a slice
  never changed is never written, so a record of a build that already had the move holds the
  source past its label and no data of the receiving slice. A late move with the receiving slice
  held below the move is refused, as 30.4 says.
- **A new player** is a record that holds no data of any declared slice, live or retired: every
  live slice from its default at its last version, no step and no move run. A move that gives nil
  leaves its slice at its default.
- **A retired slice stored at its removal number** (one above its list) is taken as not held:
  its data, if a write ever left some, is not decoded and leaves the key with the next save.
- **`removed` is every retired slice**, held or not, with its number in `versions` (one above its
  list) and 0 in `serializers`: every save of the session writes the number, so a record a new player
  started under this build is refused by an older build that declares the slice, and a value an
  older build created there is never moved twice. The unlocked mode writes a removal with its
  first save when the stored number is not yet the removal number (`migrated` lists it).
- **Totals of a move** are measured before it runs (the sources at their label, the slice before
  the step), and after: the slice right after the move, each live source after the step following
  its label, a retired source read after its last step as nil, a source the record did not hold as
  it stands. A measure that raises, yields or gives no number refuses with `MigrationFailed`
  (`Yielded`); a total that changes refuses with both numbers, unless it went down and `loses`
  names it.
- **A pending transaction that names a renamed slice** (the bench defect of
  `sliceRenamedDuringRollout`). The seal keeps, for each live slice, the retired slices its moves
  read (`Seal.renamedFrom`), and `reservationOf` asks a plug-in about the slice and about each of
  those old names. A transaction an older build prepared on `game` therefore reserves `progress`
  once the move ran: its committed steps, which the new build declares on `progress`, are applied
  there (`NotReserved` before), and nothing else changes the slice until they are. The core reads
  no module zone and the transactions module is unchanged; resolving the transaction before
  migrating would have needed the operations of the old build.
- **`schema()`** lists the live slices only: a retired slice is never written, so it has no pair to
  switch on.
- **The bench**: `declareCoreSlice` declares `game` retired, with the steps before `renameGame`,
  and `progress` with the move (counted by the coins and the items) and the steps after it.

**With the kinds of records of version 8** (29.3; merged on 2026-12-01, branch `chore/v8-merge`).
Each kind of record holds its own slices (`holdsSlice`: a slice with no `kind` is held by profiles
and world records). The smallest rule that keeps the lists, the numbers and the seal consistent:

- **A retired slice has a kind**, as its live declaration had: `retiredSlice({ key, kind?, ... })`,
  checked against `kinds` like a slice (`checkSliceKind`). Without it a slot slice could never be
  renamed.
- **A move stays inside one kind.** The seal refuses a step whose source declares another `kind`
  (compared as declared, so a slice with no kind and one of kind `"player"` are two kinds):
  `wallet step 1 reads inventory, a slice of another kind of record: a move stays inside one kind`.
- **One seal and one order for the registry**, computed at the first load or view of any kind.
  The graph has no edge between kinds, so the order restricted to one kind is an order of that
  kind; `runSteps` skips the steps of a slice the walk gives no position to.
- **A load or a view of a record of kind `k`** (`prepareLoad`, `findNewerData`, and the unlocked
  save's `isNewerData`) looks only at the slices, live and retired, that `k` holds: their numbers
  decide `NewerData`, only they are decoded, stepped, filled and given numbers, and `removed` lists
  only the retired slices of `k`. A number of another kind's slice in the meta is ignored, as a
  slice this build does not declare is. A tool that passes no kind looks at every slice.
- **A new record** is new per kind: a slot record that holds none of the slot's slices runs no
  step, whatever the profile of the same player holds.

### 30.14 Part 3: what is built, and the choices it made

Built on 2026-12-01 (branch `feat/slice-snapshots`): the third row group of 30.10. The testing
entry gains `snapshot` and `checkMigrations` with the types of 30.8 (`SnapshotFiles`, `Json`,
`SnapshotOptions`, `CheckMigrationsOptions`), over `declaredRegistry`, `readSnapshotFile`,
`sliceFiles`, `storedSamples`, `checkSerializerFile`, `othersOf`, `assembleRecord`, `checkRoundTrips`,
`encodeSnapshot` and `decodeSnapshot`, each with its spec where it decides something; the
libraries gain `encodeBase64` and `decodeBase64`, and `findDifference` gives the two values found
at the path after it.

Points section 30 left open, each settled by the smallest choice consistent with it:

- **Where the declarations are read.** The game's `declare` runs on an instance of the memory
  world, so every check of a declaration runs as in the game, and each slice, retired slice and
  total is declared again on a registry the test owns (`declaredRegistry`): the test seals it and
  calls `prepareLoad` on it without a session, and the core's store is not touched. The instance
  declares the kinds `slot` and `member`, since the game's configuration is not an option of 30.8.
- **The samples** of a slice are, in this order, its default, its studio value when it has one,
  and `samples[key]`: "sample 1" in a message is the default.
- **`v<m>.json` files are not compared by `snapshot`.** They are the history `checkMigrations`
  replays; comparing them would fail every time a serializer entry is appended without a step, or a
  sample is added, for no change of what was stored. A kept `v<m>.json` above the migration list
  is "a step was removed". An edited or reordered step is found by the replay only (a step that
  raises, a validator that refuses, a round trip that fails), the same known limit 30.8 states
  for a serializer entry edited in a matching way.
- **A changed sample, default or studio value fails against the newest `serializer<n>.json`**, as 30.8
  asks of entry n: the message says the sample may have changed. Before release the developer
  deletes the file in the same commit (decision 30.11, item 5).
- **`others`** lists every other slice the same kind of record holds (N7), retired ones at their
  removal number with serializer 0, as `prepareLoad` writes them with `rollout = "atOnce"`.
- **The record of a sample** (`assembleRecord`) takes, for each slice of `others`, the first sample
  of that slice's own `v<version>.json` with that file's serializer number (a pair a build wrote,
  30.1); with no such file the slice keeps its numbers and no data, as a record of the unlocked
  mode can. It is loaded with `prepareLoad` for the kind of record that holds the file's slice.
- **A late move** (30.4) is reported from the files before any replay, naming the file of the
  receiving slice and the file of the source at the version `others` shows; the samples of that
  file are not replayed, since the load would refuse them for the same reason.
- **The round trip** of a loaded slice goes through the newest entry and the game's JSON, buffers
  in their `$buffer` form, so a value JSON cannot hold fails too. `decodeSnapshot` turns back
  only a table whose one field is `"$buffer"` with valid base64.
- **A new player** is `prepareLoad` on a record with no data, with the defaults then the studio
  values, for each kind of record the game declares slices for (`player`, `slot`, `member`; a
  world record holds what a profile holds), rather than a visit on the memory world:
  `checkGameCode` already plays the visit, and `prepareLoad` is what a load of a new record runs.
- **`write` creates the folders it needs**, which the game's function does (the guide's example
  calls `fs.writeDir` on the parent): `SnapshotFiles` stays the three functions of 30.8.
- **The recipe page** is `docs/guides/roblox-serializers.md`, built from three fixtures of
  `bench/examples/docs/serializers`: `robloxSerializers`, the ten builders and their helpers in one module a
  game copies (one file to copy, rather than fifteen), `homeSerializers`, a serializer list that uses it, and
  `outsideSerializer`, the adapter of a serializer. Their specs keep the round trips and refusals of
  the removed specs, and run the snapshot test and `checkMigrations` on the serializer list. The specs of
  `record`, `array`, `map` and the serializers entry take their datatype serializers from that fixture. The
  helpers only those builders used (`checkDatatype`, `readField`, `readNumbers`, `storedNumbers`,
  `readComponents`) and `SerializerFormat` (its constants were the CFrame's) leave with them.
- **`findDifference` compares with `==` what is not a table**, as its header said: two equal
  datatypes are two objects, and a round trip of a slice that holds a Vector3 compared them with
  `rawequal`. The double run and the replay of A11 benefit too.

## 31. The developer surface after three adoptions

Three games adopted the library: a game template and two codebases of a voxel game. Their
developers listed what was awkward every day, and the owner ranked it. Subsections 31.1 to 31.5
are the first group, requirements A22 to A24, A19 and T5; 31.6 to 31.13 the second, A25 to A28
and the changes of A5, A8, A15, N3 and X5. Every change is an addition or a narrow change: a call
written before it compiles and behaves as before under both solvers, unless a subsection says
otherwise.

### 31.1 What a change answers (A22)

**`apply` answers the value it left.** A game that applies an operation and then shows the
result called `read` right after. `apply` now answers an `ApplyResult<R, T>`:
`{ ok = true, value, data }` or the refusal of a `Result`. `data` is the operation's slice as the
operation left it, the very frozen table `read` answers right after; a refusal carries none, and
the game reads the slice if it needs it. It is a field of the success and not a second return
value: LuauSolverV2 refuses `return store.apply(...)` from a function typed to return one
`Result<R>` when the call returns two values, while a table with one more field is still a
`Result<R>` under both solvers, so every existing annotation holds.

**The type of `data`.** `apply` knows only the operation handle, so the handle carries the type of
its slice: `Operation<A, R, T>`, with a third required sample, `dataSample: () -> T` (`carryData`),
required for the same reason as `sample` (9.4). Code that names an operation by its arguments and
result, `Operation<A, R>`, must keep working: a module's `handle<A, R>(..., operation:
Operation<A, R>)`, a game's table of operations. Under LuauSolverV2 a field is invariant, so an
`Operation<A, R, Coins>` is not an `Operation<A, R, unknown>`, and the only covariant field is the
`read` modifier, which the old solver lacks. T therefore defaults to `any`, with that fact on the
line: such code gets `data: any`, and every handle `slice.operation` returns has its real T.

**`applyAll`** answers `StepsResult`: on success `value`, the results as before, and `data`, the
value each step's slice holds once every step was kept, which is what `read` answers after the
call (an intermediate state is never kept, so it is never handed out). The steps are erased
(`Step` is not generic), so both lists hold `unknown`.

**The signals carry the arguments.** A listener of `changed` gets
`(id, new, old, operation, args)`: the arguments of the operation that made the change, after its
name, nil with it for a plain update. When several steps of `applyAll` change one slice it is told
once (A19), with the name and the arguments of the last of them. An `applied` event carries
`args` and `data`, the value its own step left. The arguments are the caller's table and are not
frozen here: freezing them in production would break a game that reuses an argument table after
the call (they are frozen in Studio and tests by the replay log, A11). The asked shape,
`changed(id, op, args, newData)`, would have reordered the parameters of every existing listener;
appending `args` keeps them.

**`observe` on a slice.** `slice.observe(watch)` calls `watch(id, value)` with the slice's value
in every record held now (in a stable order), then on every change (a listener of `changed`), and
with its value in each record loaded later (a listener of `loaded`); a record of a kind that does
not hold the slice is skipped. It is a method of the handle and not `store.observe(slice,
fn)`: neither solver types `value` from a generic of the same call (9.4), and `store.observe`
already takes a binder of sessions. Nothing is called at the end of a session, which
`store.observe` tells. Watchers are game code (A12), run through the yield check, and one
that raises is reported and stops nothing else.

### 31.2 Which step of `applyAll` refused (A19)

A refusal of `applyAll` said only the reason, so a game could not tell which part of a change
failed. The refusal now carries `step`, a `StepRefusal`: `index`, the position of the step in the
list, `operation`, its name (nil for an update step), `slice`, and `cause`, why, typed by what
refused it. `cause` is a union tagged by `kind`, each member with its own shape so that both
solvers keep the tag a literal, and a match on it ends with `exhaustiveMatch(cause.kind)`:

| `kind` | Reasons | What it holds |
|---|---|---|
| `refused` | `Refused` | `result`, the second result of `run`. Its type is the operation's R, which an erased step cannot carry: `unknown`, the one place the library does not know the shape |
| `failed` | `Raised`, `Yielded` | `failure`, the `Failure` with its message and stack |
| `invalid` | `Invalid`, `TooLarge` | `message`, what the slice's check or the size limit found |
| `rule` | a reason of an `allow` hook, `WrongKind`, `Duplicate` (a marker, 31.7) | nothing more: `reason` says which rule |

`step` is nil when the steps were refused as a whole: no session (`NotLoaded`, `Releasing`), steps
on several records, a slice a plug-in reserves (`Busy`, `NotReserved`), or value that may not leave
the record now (`NotConfirmed`, `Closing`, a plug-in's reason). These are decided on what all the
steps did together, after every step ran, and naming one step would be a guess. `detail` keeps
what it held, so a game that read it is unchanged. `apply`, one step, answers a `Result` as
before: its one step is the operation it was given.

### 31.3 Waiting for a player's record (A23)

A script that needs a player's data on arrival either polled `read` in a loop or listened to
`loaded` and filtered on the id, and then had no way to learn that the load had failed or that
the player had left. `waitForLoadAsync(id, maxSeconds?)` yields until the record is held and answers
its session, or why not. It answers at once when the record is held, `Closing` once the shutdown
began, and `Timeout` for a limit of 0; a negative or non-number limit raises.

**Who wakes a caller, never a poll.** A caller parks its thread in `context.loadWaits[id]` and
yields. `loadSession` answers every caller of the id with the session once the record is held
and every binder of `observe` ran (`answerLoadWaits`); a load that ends without a session answers
with its reason (`answerLoadRefused`), from `loadAsync` and from the reload after a teleport that
did not happen; the caller's own time limit is a `tasks.delay` that answers `Timeout` to that
caller alone; `closeSessions` answers every caller still waiting with `Closing` when the shutdown
begins. Each caller is answered once and woken through `tasks.resume` (E12); the timer is
cancelled when another answer comes first, and the timer's own callback clears its handle
before answering, so it never cancels the thread it runs on.

**`Left`, and the loads that answer nothing.** A load that answers `Cancelled` was either given up
by its caller, whose `cancelled()` answered true, or replaced by a newer load of the same record.
The first is the player leaving: `bindPlayers` gives up the load of a visit that ended, and
`loadAsync` documents `cancelled` as the player leaving, so the callers get `Left`, a new reason
of the union (games that end their match with `exhaustiveMatch` add a case). The second answers
nothing: the newer load will. `Held` answers nothing either: only the quiet load of a tool gets it,
and the player's own load may follow.

**Why not watch the players port.** The port knows departures directly, and an earlier draft
subscribed to it. The port is a single observer in the testing entry and is meant for
`bindPlayers` alone (`ServiceTypes.PlayersPort`), and a departure before the load starts is the
only case it would add. Without a time limit, a caller for a player who never comes waits until
a load of that id answers; the documentation shows the call with a limit.

**What it does not do.** It never starts a load: the game's loader (`bindPlayers` or its own
`loadAsync`) does. It does not follow a session after it answered: a session lost later is
`sessionLost`.

### 31.4 Calls bound to a player (A24)

`Id` stays `number | string` (owner's decision): a profile, a world, a slot and a member record
share one id space (N7), and the callbacks keep giving that id. What a script holding a Player
lacked was the other direction: every call took `player.UserId`, and a helper written by each game
to bind them. `forPlayer(player)` answers a `PlayerHandle`: `read`, `apply`, `step`, `edit`,
`applyAll`, `waitForLoadAsync` and `userId`, each the instance's call with the player's user id
(`createPlayerHandle`). It is the smallest set that covers a script's daily work; the loads,
releases, teleports and views stay on the instance, where a game's player loader calls them.

**Why the player is `unknown`.** The type would be `{ UserId: number }`, but the old solver does
not take a `Player`, an instance, for a table type, and the library is analysed without the Roblox
definitions that would name `Player` (section 0 of the requirements). `userIdOf` checks at run
time that it got a table or an instance with a numeric `UserId`, and raises otherwise with what it
got, so `forPlayer(player.UserId)` is caught at its first run. A table with that field is a player
too, which specs and tools use.

**A step for another id.** `applyAll` on a handle refuses with `SeveralRecords` a step whose id is
not the player's, so a step made with the instance's `step(otherId, ...)` cannot change another
record through it.

**Not cached.** A handle is a small table of closures over the instance and the id; it holds no
session, so one kept across a departure and a return still works, and answers as the instance
would (`nil`, `NotLoaded`).

### 31.5 Receipt handlers that change (T5)

`handleWith` refused a second handler for a product and nothing removed one, while the games read
their product ids from place attributes that change while a server runs. Two shapes were
possible: a handler that can be replaced and removed, or one more call, `handleAny(fn)`, called
with the product id when no specific handler exists. The first is built.

**What changes.** `handle` and `handleWith` return the function that removes the binding they
made. Binding a product that has a handler replaces it, with the warning `receipts: the product
<id> had a handler, which this one replaces`: a game that rebinds after an attribute changed is
told, and a game that binds twice by mistake sees it in its output. Each binding is a table of its
own (`bindings[productId]`), so the remover of a binding that was replaced since does nothing: a
game that removes the handler of the old product id cannot remove the new one by accident.
`products()` answers the products bound now, for `BindReceiptHandler` to be called again.

**Why the receipt guarantees hold.** A purchase is granted once because the purchase ids of the
record decide it, never the handler: `processReceipt` answers from the ids known saved and from
the ids in memory before it looks a handler up, so a purchase granted under a handler that was
replaced or removed is answered `PurchaseGranted` on replay and never granted again. The handler
is read once, synchronously, right before `host.within` runs it, so no replacement can come
between the lookup and the grant. A product with no handler answers `NotProcessedYet` and grants
nothing, as before: the platform asks again until a handler exists, so a removal between two
deliveries loses no purchase.

**Why not `handleAny`.** A fallback handler takes every product the game has no handler for,
which makes "an unknown product is not granted" a property of the game's fallback instead of the
library's: a fallback that grants by a lookup in attributes would grant a product it misreads. It
would also leave `products()` without a meaning for the filter of `BindReceiptHandler`, whose
handler without a list already takes every product no other handler claims (section 0). Replacing
and removing keeps one handler per product id, which is what both entry points need.

### 31.6 Operations with no arguments (A25)

A daily claim or a starter pack takes no argument, and games wrote a dummy one:
`run = function(data, _: nil)` and `apply(id, claim, nil)`. Measured with luau-lsp 1.69.0: an
`operation` whose `run` has one parameter leaves A a free type under the old solver, so
`apply(id, claim)` fails with "expects 3 arguments" until another call fixes A (to nil, or to
anything); LuauSolverV2 accepts it, and then also accepts `apply(id, claim, 5)`. Neither is
right, and no default of a generic can fix it: a generic of a call has no default.

**A second declaration.** `slice.action({ name, run = function(data) ... end })` declares the
same registry entry as `operation`, through the one helper both use (`declare` in
`createSliceHandle`), and answers an `Operation<nil, R, T>`. With A fixed to nil, both solvers
accept `apply(id, action)`, since a missing argument is nil, and refuse an argument that is not
nil. At run time nothing is new: the core calls `run(data, nil)`, and a function of one
parameter ignores the second. `once` takes no argument either (`once: (() -> string)?`).

**Why not a change of `operation`.** An optional `args` in `apply` (`args: A?`) would let
`apply(id, earn)` through for an operation that needs its amount, which is the error A16 exists
to catch. Overloads of `apply` are intersections of generic functions, which the old solver
resolves badly. A method of its own keeps every existing call as it was. The examples of the
documentation that wrote a dummy argument (the starter pack of the receipts page, the clearing
of a plot on the options page) use it now.

### 31.7 Once per record (A26)

> **Historical.** The markers of the core are removed: once per player is a field of the game's slice.

`once` names an application for `applied` and the audit, and the core remembers nothing of it.
The games wanted the other thing: a starter pack, a code, the gains of the first visit, granted
once in the life of a record, and each kept a slice of hand-made markers for it.

**The smallest design.** An operation declares `marker = function(args) return "Code." .. code
end`. `runStep` calls it after `run` and the slice's checks, inside the same game-code thread
(a raise or a yield refuses the step), and checks it is a name of 1 to 100 characters.
`applySteps` then refuses the step with `Duplicate` and the name in `detail` when the record
holds it or an earlier step of the same change sets it (cause `rule`, A19). Once every step is
accepted, `keepMarkers` adds the new names to the record's zone `markers`, each with the time it
was first set, by replacing the zone, so a save's snapshot keeps what it saw. Decided steps of
a transaction set their marker and are never refused by it: their prepare was. A trial sets
nothing.

**Why it holds across servers and visits.** The marker is set in the change that grants, in
memory, and the save that carries the grant carries the zone: one write, so a crash loses both
or neither. Only the session that holds the record changes it (P1), and the next server loads
what that session saved, so the second grant meets the marker wherever it comes from.

**Inside record format 2.** Format 2 already carries zones it does not know through every
write (`mergeZones`), so the markers need no new field of `meta` and no new format. The zone
belongs to a plug-in of the core, `markers`, whose merge writes memory, as the records plug-in
does for the index. It is registered by the first declaration of a marker, so a game that uses
none keeps the name free for a slice and pays nothing; a server of a build without markers
carries the zone untouched. Declaring the first marker after the first load raises, since a
plug-in must meet every session; an `unlocked` instance refuses it, since several servers write
its records (C3).

**What it is not.** A marker is never removed: a daily reward keeps a stamp in its slice. Every
marker stays in the record, so it counts in its size (E7): one per code, not per purchase. No
read of the markers is public: a refusal says it, and a game that shows "claimed" keeps that in
its slice. `once` is unchanged, so no game that used it sees a refusal it did not ask for.

### 31.8 The game's last word before a save (A27)

A game that keeps play time or a round's state outside the record had two poor ways to put it
in before a save: a `beforeSave` collector on each slice, which replaced the slice in memory
without firing `changed` and without the checks of an operation, or nothing at all before the
last save, since an update during a release is refused (`Releasing`).

**A hook per instance.** `store.beforeSave(hook)` adds `hook(id, last)` to
`context.saveHooks`; `runSaveHooks` calls them in the order they were added, through the yield
check (A12), for one record whose session is `Held`. Since the session is held, the hook
changes the record with the calls a game uses everywhere else: `apply`, `update`, `applyAll`,
with `allow`, the slice's checks, value through operations, the replay log and `changed`. The
snapshot is taken after it, so the save carries what it did.

**When it runs.** `saveSession` runs the hooks with `last = false` before every save that keeps
the session: the periodic save, `saveAsync`, the save a module asks for. A save that ends the
session runs them when it is asked for, with `last = true`, before the data becomes read-only:
`startRelease` (a departure, `releaseAsync`, the shutdown through `closeSessions`, a release
another server asked for) and `teleportSession`, each before it sets the state. The release's
own write then skips them, so they run once per release, and nothing runs for a session that is
no longer held. A hook that released the record itself (a hook may call `releaseAsync`) has
started what `startRelease` would do: it answers that release's gate.

**The collectors fire `changed`.** A slice's `beforeSave` collector still runs at the snapshot,
after the hooks, and on a release too, since it reads state the game keeps outside. What it
returns now fires `changed` with the old value and no operation, as a plain update does, so a
watcher of the slice (`observe`) is never behind the record. It is still not an update (no
`allow`, no check that value leaves through an operation): a collector hands over state the
library could not see, and a release must not refuse it.

**Not chosen.** A hook per record (`beforeSave(id, fn)`) would leave a game to register it at
each load and remove it at each release; one hook given the id does the same with no
bookkeeping. A last-save signal fired after the snapshot would be too late to change anything.

### 31.9 Reset and erase one record (A28, X5)

What existed: the reason `Erased`, the erasure mark and the fence of a slot's deletion
(`fenceRecord`, 29.3), and the erasure templates of version 8 (N6), Roblox's automatic path.
What was missing: a call that puts one record back to its defaults, which admins, the specs of
a game and support needed, and a public call for the webhook path of X5, which only the
deletion of a slot used inside the core.

**`resetAsync(id)`.** A record this server holds is reset through its session: `resetSession`
asks every slice of the record whether a plug-in reserves it, and refuses the whole reset with
that reason if one does; else it puts a fresh copy of what a new record starts with in each
slice (`keepSlice`, the replay log), then tells `changed` with no operation, and the call asks
for a save and answers its outcome. A record nobody holds is taken by a quiet load, reset, and
released, whose save carries it. A record another server holds is never taken: the quiet load
answers `Held` once it sees the holder renew. A reset is not an update: lowering a total is the
point of it, so no value check refuses it, and it is counted (`records.reset`). The zones stay:
the purchase ids (T5), the markers (A26) and the transfers on their way, so a reset never grants
a paid product or a starter pack twice and never loses a gift.

**`eraseAsync(id)`.** The steps 2 and 3 of a slot's deletion become `eraseRecord`, which both
the deletion and the new call use: release here if held here ("Busy" while value is on its
way), the erasure mark in one conditional write, a quiet load first when the mark finds a
holder, then the removal of the key. A session elsewhere that believed it held the record finds
the mark at its next save and ends with `NotOwned`, which is what X5 asked of the webhook path.
It erases one record: the index of a profile lists its slots and member records, so the recipe
erases those first and the profile last, and the data store template of N6 covers whatever a
crash leaves. Automatic erasure stays the first path; this call is for the keys no template
names and for the `RightToErasureRequest` webhook.

**Not built.** An erasure of everything about a player across other records (a world's member
list, a leaderboard) is the extended erasure of X5, still the game's.

### 31.10 Environment names stay a closed set (N3)

A game with three deployments, `pvp-dev`, `pvp-staging` and `pvp-prod`, found no environment of
its own and pushed the deployment into its `game` prefix. The question was whether to allow any
environment name. The set stays closed, and the pattern is documented
([Options](reference/options.md#what-is-not-an-option)).

**Why not free names.** An environment is not a label: it is the switch of three guarantees.
`production` is the one Studio never touches (N3, `resolveContext` and `buildName` raise), and
the one where a silent rename of the stores stops the start unless the configuration states a
reset (N5, `manifestTransform`); `studio` is the one where the negative user ids of a local
playtest are accepted (section 0, `buildName`, `locateRecord`). A free name carries none of
this. Freeing the names would need a second field to give each name its class, and a name
given the wrong class, or none, would drop the Studio refusal on the very data it protects;
today a live server that sets nothing is `production`, so the set fails closed. `parseName` reads
the environment back from a store name into the same closed union, so a tool that parses a name
knows its class too.

**What a game with several deployments writes.** Data stores belong to one experience, so
deployments in separate experiences never share a store, and each keeps the default: no prefix
is needed at all. Deployments that share one experience map each to its class (`test`,
`staging`, `production`), and a second deployment of one class goes in `game` (`pvp-qa` with
`staging`), which is the field that names a product's stores and carries no guarantee.

### 31.11 The ports a game's specs write (A8)

A game that wrapped the memory stores to count its writes, or wrote stores of its own for a
spec, required `core/services/ServiceTypes` by its path inside the package, which a release may
move. The entry now exports every type `Services` is made of: `DataStores`, `DataStore`,
`Transform`, `KeyInfo`, `Tasks`, `Server`, `PlayersPort`, `TeleportResult`, `BudgetPort`,
`RequestType`, `Json`, the log types (`LogEvent`, `LogLevel`, `LogStep`), what
`createRobloxServices` takes (`RobloxEngine`, `RobloxOptions`), and `LoadMode`. They are the
same definitions re-exported, so a value typed by one is the other, and nothing else changes.
The spec of the entry writes a counting store with them alone.

### 31.12 Players in the memory world (A8)

The memory world gave services with no players port, so `bindPlayers` raised there, and games
tested their loader by swapping modules at require time. The port the library's own specs
drive, `createPlayersPort`, now comes with every server: `world.server(jobId)` carries it as
`players`, and `world.players(jobId)` answers the stage that drives it: `join(userId)` and
`leave(userId)` stand for `PlayerAdded` and `PlayerRemoving` of one Player object,
`failTeleport(userId, result?)` for `TeleportInitFailed`, `present(userId)` says whether a
visit is under way, and `kicks` lists every kick as `"<userId> <message>"`. A departure runs in a
thread of its own, as on the engine, so a release that waits never holds the spec that made the
player leave.

**One stage per job id.** Specs call `server(jobId)` more than once for one server (the services
of an instance, then the same server's services for `bindPlayers`); each call gives the same
port, so the players of a server are one set whatever the number of calls, and
`players(jobId)` raises for a job id the world never made. A spec that sets its own port on the
services keeps it: nothing reads the world's port but `bindPlayers`. The guide shows a game's
loader tested across two servers (`studio/players`).

### 31.13 A slice declared too late (A15)

The seal of part 2 (30.6) already refused a slice declared after the first load or check, with a
message that named neither what came first nor where. A slice declared after `bindPlayers` was
worse: it passed while no player had come, and raised in the first server where one had, so
the same build failed or not with the order of arrivals.

**What seals.** The seal keeps what made it, `sealedBy`: the first load ("the first load, of
1234567890 at Main.server.luau:30"), the first view, `bindPlayers`, or `checkMigrations`, with
the game's line that called it (`callerSite`, looked up once, when nothing sealed them yet).
`bindPlayers` now seals first, through `host.sealDeclarations(what)`, before its manifest check
yields: a slice declared after it raises at once, whether or not a player came. A slice declared
after the seal raises `late slice: "pets" at Pets.luau:4 is declared after bindPlayers at
Main.server.luau:12: declare every slice before it, since the moves between slices are checked
then`. Nothing else changes: the seal was already the one place that refused it, and a game
whose declarations cannot work together now fails at `bindPlayers` in Studio, where it failed at
the first arrival.

**Why on the host.** `bindPlayers` is built on the instance's public calls and its host, as a
module is; a seal on the instance would be one more public call that only the loader needs.
Totals and uniques declared late keep their own message, which already names the slice.

## 32. Parity with other libraries

The API parity table compares the calls a game finds in the libraries it could have chosen with
the calls of this one. Each subsection here builds one or more of its missing rows, with the same
shape as section 31: a requirement, the smallest design that answers it, and what it leaves out.

### 32.1 The lifecycle of a session as the game sees it (A29, A30, E4)

**Where a record stands.** A game could ask `sessionOf(id)`, which is nil both while a record
loads and after its session ended, so a script could not tell "not yet" from "gone", nor see that
a load waits on another server. `state(id)` answers a `RecordState`, one union of string
literals: `None`, `Loading`, `Held`, `Teleporting` or `Releasing`, and a `LoadPhase` while it is
`Loading`: `Reading` the key, `Waiting` for another server that holds the record (asked to release
it, or watched until its lease runs out), `Resolving` once the record is taken and the plug-ins
resolve it before `loaded`. `recordState` reads the session of the key in `context.sessions`,
which holds it from the start of its load to its end, where `context.held` holds it only from
`loaded`; a session the core holds but has not announced is still `Loading`, since the game cannot
read it yet. The two internal states of a teleport, `Teleporting` and `Resolving`, are one for the
game: the profile is read-only in both. The load loop sets the phase at each turn
(`acquireRecord`), and `loadSession` sets `Resolving`.

**Choices.** No `Released` and no `Refused`: the server keeps nothing per id once a session is
over, so that no table grows with every player who ever visited, and `None` covers a record
never loaded here, a released one and a load that stopped. How a session ended is told once, by
`released`, and why a load stopped by `loadAsync` and `waitForLoadAsync`. Migrations are no phase:
they run inside the transform of the load's write, on a copy, without a yield, so no caller can
see them under way. The phase is an answer of the same call and not a field of a table, so the
common test stays `store.state(id) == "Held"`; the old solver widens the literals a call
answers when they are bound to a local with no annotation (requirements, section 0), as it does
for `saveAsync`, so the guide annotates the local.

**Why a session ended.** `released(id, how)` said how the write of the release ended (`Saved`,
`Requested`, `NotOwned`, `Unknown`), and a shutdown gave `Saved` as a leave did, so a game could
not tell a player who left from a server that closed, and the last call of a `beforeSave` hook
(31.8) had no reason at all, where ProfileStore's `OnLastSave` has one. The reason is now an
`EndReason`, set on the session when its release is asked for, by the code that asks: `Left`
(`bindPlayers`, or the game), `Released` (the game, the default of `releaseAsync`, and the release
of a reset), `Shutdown` (`closeSessions`), `Teleported` (the write of `teleportSession`, before
its state changes), `Requested` (a save that saw another server's request), `Replaced` (a newer
load of the same record here), `Erased` (`eraseRecord`, for `eraseAsync` and the deletion of a
record), and `LoadStopped` (a load that took the record and gives it back before `loaded`). The
slots and member records of a player take the reason of their profile (`releaseOwned`). It goes
to `startRelease`, which passes it to the hooks (`runSaveHooks` gives it only with `last`) and
keeps it, and `endSession` fires `released(id, how, reason)`.

**Choices.** The reason is a third value and not a new meaning of the second: a game that
compares `how` with `"Saved"` sees what it saw, as A22 appended `args` to `changed`. A release
asked for during a teleport replaces `Teleported`, since that release takes the record and the
player is not sent. The reason does not change with the outcome: a release for `Left` whose write
found the record taken is `NotOwned` and `Left`. A session lost to another server without a
release keeps `sessionLost` and no reason: nothing of it was asked, and no hook runs for it, so
"taken by another server" is told by that signal, or by `how` being `NotOwned`. A load refused
before it took the record has no session to end; its reason is the load's (`loadAsync`,
`waitForLoadAsync`). A game gives `releaseAsync` only `Left` or `Released` (`GameReleaseReason`),
checked when called, since a `Requested` given by a game would make a teleport answer `NotOwned`.
This is the one narrow change of this subsection: `releaseAsync` takes a second, optional
argument, so a call is unchanged, but under LuauSolverV2 the function itself no longer fits a
field typed `(Session) -> SaveOutcome`; the bench's sweep of transactions wraps it.

**The shutdown, told to the game.** The modules heard of a shutdown (`host.closing()`, a
plug-in's `beforeClose`), and the game did not: it learned it from a call answering `Closing`,
after it had opened a shop or begun a trade. `store.closing()` answers `context.closing`,
true from the start of `closeSessions` and for good, and `signals.closing` fires once, right
after the mark is set and before anything yields: before the plug-ins are told, the callers of
`waitForLoadAsync` answered and any record released. The game hears first because its listener is
synchronous and costs the shutdown nothing, while `closePlugins` may wait several seconds; a
listener that wants to save something does it through `beforeSave`, whose last call comes with
`Shutdown`. It is a signal of the instance, like the others, so a listener is game code (A12):
one that yields or raises is reported and the shutdown goes on. A restart announced (E8) is no
shutdown and fires nothing: the players who stay keep playing. `beforeClose` stays for the
modules, which may yield there; the game has no such hook, since the time of `BindToClose` belongs
to the releases.

### 32.2 What a game can know about a record (A31)

Two of the owner's games compute `isFirstSession = SessionLoadCount <= 1`, and the libraries they
left (ProfileStore and its kin) hand a profile its first session time and its count of sessions.
Item 31 of 27.1 (A20) designed those facts with the time away and was not built: the owner made
the times a module for later. What is built here is the smallest part of it a game asks for, in
the very place 29.5 gave it, so nothing is stored twice when A20 lands.

```luau
-- RecordTypes
export type Clock = { sessions: number } -- the zone meta.clock
export type KeyFacts = { created: number, updated: number } -- seconds, the service's clock

-- KuraTypes
export type RecordInfo = {
    isNew: boolean,
    sessions: number,
    created: number?,
    updated: number?,
    format: number, -- RecordFormat.FORMAT
    versions: { [string]: number }, -- per declared slice, as the saves write them
    serializers: { [string]: number },
    userIds: { number }, -- the key info's, as the last write carried them
    metadata: { [string]: unknown },
    holder: RecordHolder?, -- in a view of a record another server holds
}
export type RecordHolder = { server: string?, place: number?, since: number? }
-- View gains `info: RecordInfo?`, nil when the key holds nothing}
loaded: Signal<Id, boolean, number> -- id, isNew, sessions
info: (id: Id) -> RecordInfo? -- no yield; nil when no session is held here
```

- **The count is a zone, not a field of the core.** `meta.clock` is the name 29.5 chose. As a
  zone it is carried as it is by every write that does not know it: the saves, the deposits of
  the inbox, the transactions, and a build older than this one, which keeps the zones it does
  not know (4.1). Only write 1 changes it (`countSession`), so no other transform had to learn
  it, and no plug-in may claim the name (`createHost`). The other fields a newer build puts in
  the zone are kept.
- **What counts.** Write 1 of a player's load adds one. A quiet load (a tool, `resetAsync`)
  adds nothing, and so does the `unlocked` mode, which writes nothing at a load. A write 1 run
  again after an error, or adopted at the next turn (E2), finds its own count already in the
  key and adds nothing more: the count is part of the complete state of write 1.
- **A record from before the zone** starts from its epoch, the number of acquisitions it had,
  tools' included: a played record is never taken for a new one. 29.5 counted from the first
  load under version 8 instead; that would have told every existing player it was their first
  session, the one thing `isNew` must not get wrong.
- **`isNew`** is `sessions == 1` after a counted acquisition: the load that created the record,
  or the first player load of a record a tool or a module made first (a deposit in the inbox of
  a player who never played). An unlocked load says new when the key was absent.
- **The times** come from the service's key info, never from a server's clock: `created` is
  `CreatedTime`, `updated` the `UpdatedTime` of the last write of the session that landed, or of
  the read its record was adopted on. Nothing is stored for them. They are dates to show; the
  time away and the last owner write stay A20's.
- **`info` and `loaded`.** `loaded` fires with the two facts, so a starter screen needs no second
  call; a listener that takes only the id is still a listener under both solvers. `info(id)`
  answers from memory, frozen, and nil when this server holds no session for the id.
- **The numbers of each slice** (row 65 of the parity table). The record format 2 keeps one
  migration version and one serializer version per slice (30.1); a session holds them as its load
  prepared them (`session.versions`, `session.serializers`), which is what its saves write. `info`
  gives those, not the numbers the key held before the load: they are the numbers the data in
  memory is at, and the key holds them from the first save. A slice this build does not declare
  is not listed: its numbers stay in the key, which a view of a newer build reads. The format is
  `RecordFormat.FORMAT`, since a load refuses any other.
- **The key info** carried (`carryKeyInfo`): the user ids and the metadata of the last write, or
  of the read the record was adopted on, copied once into `KeyFacts`. A copy, frozen: nothing a
  game does with it reaches the key, and the core never writes metadata of its own.
- **Who holds it** (row 20). A view already said `held`; it now carries the same `RecordInfo`
  (`storedInfo`, pure, in `decodeView`), from the key and the key info of its read: the numbers
  as stored, every slice of the key included, and the count of the zone, or the epoch for a
  record from before it. `holder` is nil unless a session owns the record. Its `server` is the
  job id in the session id (`parseSessionId`), nil for an id this library did not make. Its
  `place` and `since` come from the zone: write 1 stamps `clock.holder = { session, place, since
  }` when it takes a record, quiet loads included, with the place and the date of `written`. They
  are given only when the stamp names the session that owns the record now, so a holder of an
  older build is never described by the stamp of the session before it. `since` is the holder
  server's own clock, as `written.at`: a date for people, never for a duration (A20). The stamp
  stays after a release and is replaced at the next acquisition; nothing reads it but a view.
  A view of a record held here answers the session's info, with no holder. Nothing in it can
  take a record: it is frozen, and a takeover stays the load's (7.5, P3). This is the `times` 29.1
  left unbuilt, without the time away.

**Proofs.** `sessionInfo.spec.luau`: a created record is new, the next load on another server is
not and counts 2, with `created` kept and `updated` moved by the service's clock; a quiet load
does not count and the next player load is new; an acquisition that landed and raised counts
once; a record from before the zone with epoch 3 counts 4 and is not new; a plug-in cannot claim
the zone; the numbers of a slice migrated at the load (1 stored, 2 after), its serializer, the user
id the first write gave the key, and a frozen `versions`. The completion case `info` under both
solvers, and the fixture types `loaded`'s arguments. `storedInfo.spec.luau`: a view of a record held on
another server names that server, its place and the date it took it, frozen; a free record and
one held here name none; an absent key has no info; a stamp of another session, or none, gives
the server alone, and a record from before the zone counts its epoch. Completion case
`view.holder`.

### 32.3 Health of the data stores (A32, X3, I4)

What existed: the counters of X3 through `report.count` (a game's collector sees them, the game
itself does not), the budget of E3, which holds back the saves that can wait after a throttle
code, and saves that fail and are tried again. A game could not ask whether the stores are
failing. ProfileStore has `IsCriticalState` and `OnCriticalToggle` (critical from 5 failed calls
in 120 s), DataKeep a `CriticalStateSignal`, Scribe `GetStatus` and `OnStatusChanged`.

**The state.** `health()` answers `"Healthy"`, `"Degraded"` or `"Outage"`, a union of three and
not a boolean: a game greys out a shop while degraded and shows a banner during an outage.
`signals.healthChanged` fires with the new state at each change, once, and `health.<state>` is
counted for the alerts. One monitor per instance (`createHealth`, in `context.health`), so the
signal of an instance tells of the calls that instance made.

**What feeds it.** Every data store call of the core is told to the monitor by `tellCall`, from
the answer of `callWithin` it already has: write 1 of a load (`acquireRecord`), write 2
(`sendSave`), a fresh read (`readFresh`, which the load loop and the checks of a save use), and
the read of a view (`readView`). A call that returned is answered, whatever its transform
decided; one that raised is throttled when `classifyThrottle` names a limit, failed otherwise;
one with no answer within `CALL_TIMEOUT_SECONDS` is a timeout. The last three are incidents. The
budget is read when the state is judged: a budget that holds back the saves that carry changes
(`waitFor("changed") > 0`, a pause after a throttle code, a full allowance or a low server
budget) degrades the stores with no incident, since changes then wait in memory.

**The thresholds** (`HealthFormat`). The calls and incidents are counted by the second over
`WINDOW_SECONDS` = 120, ProfileStore's window. `"Degraded"` from `DEGRADED_INCIDENTS` = 2: one
failed call is the noise of a busy service, and two in two minutes say that something keeps
failing. `"Outage"` from `OUTAGE_INCIDENTS` = 5, ProfileStore's figure, when they are also at
least `OUTAGE_SHARE` = half the calls of the window: a full server that saved a hundred times in
two minutes and met five throttles is degraded, not out. They are constants, not options: the
state is information, and a game that wants another line reads `health()` and counts on its own.

**Going back.** An incident leaves the window on its own: each judgement sets one timer for the
second the oldest incident leaves (`tasks.delay`), which judges again. An outage stops the saves
too, so a state that only calls could move back would stay `"Outage"` on a quiet server.

**Left open, decided here.** The circuit breaker of I4 is not built (section 15, item 41): when
it is, the loads it stops make `"Outage"`. The calls of the records of N7 (index, members, the
fence and removal of a key) and the probe of A18 are not told: they are rare and each answers
its own caller. The health is per instance and per server; the experience's view is the
collector's, from the counters (X3).

**The game's sinks** (X3). `createRobloxServices` took `count` from the game and printed
everything else: an error caught in a listener, a collector or a resumed thread went to `warn`
with `[kura] error: `, and the events of X7 to `print` and `warn`, where a game with its own
logger (an analytics service, a webhook, a ring buffer for support) could not reach them without
wrapping the services by hand. `RobloxOptions` now takes `fail(message)` and `log(event)` next to
`count`. A sink given replaces the output for what it receives, as `count` does: the game's logger
decides whether it also prints, and nothing is told twice. `report.warn`, the advice of the
library to the developer (a slow copy, a large record), stays on the output: it is for the person
at Studio, and a game that wants it too wraps the services as before. The core already hands each
event of the log over in a thread of its own, so a sink may yield; `fail` is called where the
error was caught, and a game sink that yields there holds nothing of the protocol, since every
caller of `report.fail` has already finished the step it reports.

**What a game sees of its saves** (A32). `saveInfo(id)` answers, for a record this server holds,
a frozen table read from the session with no request: `savedAt`, `outcome`, `dirty`, `bytes`.
A game shows "saved 10 s ago" from it, warns a player who leaves while `dirty` after a failure,
or watches a record grow toward the limit of a key. Decided here, each the smallest reading:

- `savedAt` is `clocks.time()` (this server's `os.time`) when a save of this session answered
  `Saved`, set in `saveSession`. A20's times are on the service's clock because they compare
  sessions on different servers; this one compares with the server's own now, for display, and
  the service's `UpdatedTime` would cost a read.
- `outcome` is what the last save answered, whatever it was (`Saved`, `Failed`, `Unknown`,
  `NotOwned`), not `lastOutcome`, which only follows what tells of the lease.
- `dirty` is true when a slice changed at a revision the last confirmed save did not carry: the
  same test `saveSession` uses to know which slices a save carries (`changed` against
  `savedRevision`). The zones of the plug-ins (an inbox, markers) are not counted: they belong to
  modules and are saved with their own guarantees.
- `bytes` is the size of the whole record its last confirmed save measured (`recordBytes`,
  E7), nil before the first save of the session: nothing is measured at the load.
- Nil for a record not held here: a view (A17) tells nothing of saves, and another server's
  saves are its own.

### 32.4 Corrupt records: signal and quarantine (I4)

What existed: a load refused a record that does not load as a record of this library, or a slice
that does not decode or validate, with `Corrupt`, took no lock and wrote nothing (section 10, S3).
The key stayed as it was, which kept the bytes, but nothing told the game, the `quarantine` kind
of `NamingFormat` was declared and used nowhere, and an admin had no way back but a hand-written
`UpdateAsync`.

**The copy.** `acquireRecord` decides every refusal on a fresh read (a refusal inside write 1
cancels and reads again), so the raw value is the one that fresh read returned. Before the load
answers, `quarantineRecord` writes it to the quarantine key of the record with the key's
`Version` and `UpdatedTime`, the detail of the refusal, the time and the job id. One
`UpdateAsync` that writes only on an absent key: the first copy of a record stays, and a load
tried again, on this server or another, writes nothing more (`records.quarantined` counts one).
The record's own key is never written by a refused load, so the newest corrupt value is always
the one it holds; the copy keeps the first. The copy carries the player's user id in its key
info, so Roblox's erasure tools find it. Best effort: a copy that fails or gives no answer is
warned about and counted (`records.quarantineFailed`), the load answers `Corrupt` all the same,
and the next load copies. A key that held nothing (a fresh record its validator refuses: a
broken build) has nothing to copy. A view (A17) still neither copies nor fires: it never stood
for a load.

**The name.** `nameQuarantine` names it through `buildName` with the kind `quarantine`: store
`<storeName>.quarantine`, and the key
of the record for a profile (`u<userId>`, with `.t<tester>`) and a world (`w<id>`); a slot or a
member record, whose user id is in its store name, gets `u<userId>[.t<tester>].s<slot>` or
`.w<world>`. One copy per record, not one per `UpdatedTime` as section 10 first said: a key per
version would need a list to be found again, and the record's key already holds the newest
value. An isolated tester (N4) gets the copies of their override. A copy whose key would pass
50 characters (a long slot name under a tester) is not written, and warned about.

**The signal.** `signals.corrupt` fires `(id, detail)` once per refused load, after the copy, for
the game's monitoring: an alert on a rate, not a kick (the load already answered `Corrupt`, and
`bindPlayers` sends the player away as for any refusal). Counted as `records.corrupt`.

**The repair.** Three calls of the instance, in the recipe "Repair a corrupt record":
`readQuarantineAsync(id)` reads the copy fresh (nil when there is none, `ReadFailed` when the read
fails). `repairCorruptAsync(id, record)` puts a fixed record back: the value must load as this build
would load it (`readRecord`, not erased, `prepareLoad`), else `Invalid` with why; then one
conditional write puts it in the key only while the key still holds a value a load refuses as
`Corrupt`, so it never writes over a record that loads, an erased one, a newer build's one or an
absent key (`Invalid`). The owner is cleared and the epoch is the larger of the two, so the next
load takes the record at once and no older session can save over it (P1). The copy is then
removed, so a later corruption is copied again. `eraseAsync` erases the record as before and
removes its copy, which holds the same player's data (X5).

**Choices left open by the row.** No reason was added: a restore refused for the state of the key
is `Invalid` with a detail, and a write with no answer is `SaveFailed`, after which a second try
answers `Invalid` if the first one landed. `repairCorruptAsync` writes the record the admin gives as it
is, apart from the owner and the release request: repairing it is the admin's work, the library
only refuses what would not load. The erasure templates of N6 do not name the quarantine store:
`eraseAsync` and the user id in the key info cover it. A record whose slice is corrupt while its owner
field still names a session (a server that crashed holding it) is not erased: the quiet load
that waits for that holder answers `Corrupt`; the admin restores it first, or removes the key by
hand.

### 32.5 Small module gaps: withdrawing a transfer (T3)

**Withdrawing a transfer (T3).** DataKeep lets a sender change or remove an update the receiver
has not taken yet (`ChangeActiveUpdate`, `RemoveActiveUpdate`). Here `inbox.outgoing(id)` showed
the entries on their way and nothing could take one back. `inbox.withdraw(id, key)` now does,
for one entry of `outgoing`, and answers a `Result` at once, without yielding.

The rule that keeps exactly once: an entry can be withdrawn **only while no deposit of it was
ever tried**. A deposit is made by the owner of the source while it holds the record, or by a
sweeper on a key nobody holds (11.3). The session that sent the entry holds the key from the
send on, so while its own loop has not started a deposit, no target holds the entry and none
can take it. The source keeps the keys of the entries it sent and has not started to deliver
(`unsent`); the delivery loop removes a key just before the deposit that may yield, and checks
that the entry is still in memory, since one withdrawn while an earlier deposit of the same pass
yielded is in the list the pass read first. Once a deposit started it may have landed, so the
answer is `TooLate`, and the entry arrives once as before. An entry the load found in the outbox
is never withdrawable: the session before may have deposited it.

**The give-back.** The transfer's credit, applied to the sender with the entry's arguments
(origin `restore`, so an `allow` hook is asked), and the removal of the entry from the outbox
are one change of memory, so they reach the key in the same write. The credit raises what the
debit lowered (11.3), so it gives the debit back without a third operation to declare. A credit
that refuses on the sender (another kind of record, a refusal of the game) refuses the
withdrawal, and nothing changes. A withdrawal needs value free to move (`NotConfirmed`
otherwise): during a release or an unknown save, the release write may carry the entry while
the memory that withdrew it is dropped, and the sender would be told `Withdrawn` of a transfer
that is delivered. The `Pending` of the send settles as `failed`, with the new reason
`Withdrawn`.

**The sequence.** `sent` keeps its number: a sequence number never goes down (the merge and
`raiseCounters` would raise it again, and a reused number could meet a deposit of the old one).
The withdrawn number is a gap, which the target already crosses: it credits every entry above
`applied`, in order, and never waits for a missing one. Deliveries of a pair stay strictly in
order, since the next entry is deposited only once every earlier one still in the outbox is
confirmed.

**Choices.** No `change`: the amounts of an entry are what its debit took, so changing its
arguments in place could credit more than was taken. A game changes a gift by withdrawing it
and sending a new one. A withdrawal is durable at the next save like any change: if the session
is lost before, the record goes on from its last save, where the entry is still on its way, and
is delivered once. Withdrawing an entry after its deposit started (DataKeep can, since its
receiver reads a shared list) would need the receiver's owner to agree, a second protocol across
keys: not built, and listed as left.

### 32.6 Gifts bought for another player (A33)

Scribe sells a gift with `PromptGift`, `OnGiftReceived` and `GiftCooldown`; the owner's game
template with `promptGiftAsync` and `deliverGiftClaimsAsync`. Here the parts existed: a grant of
the receipts module (`handleWith`) that calls `inbox.send` leaves the outbox entry and the
purchase id in one write (11.2), and the inbox delivers it once (T3). What was missing is the
receiver: a receipt names the buyer and the product, never the player the buyer chose.

**The module `gifts`** (`createGifts(store, receipts, inbox)`) is that composition, packaged.
`prepareAsync(giver, receiver, product)` puts the receiver in the zone `giftIntents` of the
giver's record (product id as text, then `{ to = receiver }`) and saves it with `saveAsync`, the
game's forced save, so the limit per record of E6 bounds a player who clicks the gift button
again and again. The game opens the purchase prompt only when it answers ok. `product(productId,
transfer, argsOf)` binds the product with `receipts.handleWith`; its grant (`grantGift`) reads
the intent, calls `inbox.send(buyer, receiver, transfer, argsOf(receipt, receiver))` and removes
the intent, all inside the receipts module's `host.within`: the purchase id, the outbox entry and
the removal are one change of memory and leave in one write. The zone is the plug-in's, and
only the session that holds the record writes it (P1), so its merge keeps memory.

**Why it holds.** The giver's purchase is granted once by its purchase id (T5), whatever the
handler does. The receiver is credited once by the inbox (T1, T3), online here, on another
server, or at its next load. An intent saved before the prompt survives a crash of the giver's
server: the platform replays the receipt where the giver plays next, which loads the intent with
the record.

**Choices left open by the row, and the smallest one taken.**

- *No intent when the receipt comes* (a prompt the module did not prepare): the grant answers
  false, the receipt `NotProcessedYet`, counted as `gifts.refused.noIntent` with a warning. The
  gift is never granted to the buyer instead: the game may not sell that good to the buyer.
- *One intent per product per giver*: a newer `prepareAsync` replaces the older. A receipt still
  in flight when the giver prepares another gift of the same product goes to the newer receiver.
  The purchase is still granted once and reaches one receiver the giver chose; a queue of intents
  would instead send a purchase to the receiver of a prompt the giver cancelled.
- *A send the inbox refuses* (a closed switch, a full outbox, a target erased) changes nothing:
  the grant answers false and the platform asks again later.
- *No cooldown in the module*: the forced-save limit bounds the writes, and a game that wants a
  wait between gifts writes the cooldown of the recipes page with its `allow` refusal.
- *The debit moves nothing*: the buyer paid Robux. The game declares the transfer, as for any
  gift, so the credit is its own operation, checked and audited like the others.

**Two recipes of the same wave.** Two more rows of the parity table needed no call, only a page:
perks granted and revoked (a slice and two operations, the recipe `perks`), and cooldowns (the
recipe `cooldowns`). Both are on the recipes page with a fixture its specs run.

**The clock of a cooldown.** The row asked for service time, never `os.time` compared between
servers. The library answers no time of the service yet (`timesOf`, A20, is not built), so the
recipe takes `now` from the game and states which clock it needs. What it can guarantee with any
clock is kept in `peek`: the wait left is clamped to the full length of the cooldown, so a server
whose clock is behind the one that started a wait never makes it longer, and one ahead shortens
it by its offset at most. The refusal is an `allow` hook answering `Limited`, the reason of a rate
limit, so the guarded operation is refused before it runs and changes nothing; the operation and
the start of its wait are one `applyAll`, so neither lands without the other.

### 32.8 Admin tools: export and versions (X2, X5)

**What existed.** A view (A17) reads one record with no session, `listRecords` lists a player's
slots and member records from a profile held here, and `resetAsync` and `eraseAsync` act on one
record (31.9). What was missing: one call that answers a player's data-access request with every
record of theirs, without taking any of them; and the restore X2 describes, which no call made:
the versions of a key, and one of them brought back through a session.

**`exportAsync(userId)`.** `exportPlayer` reads the profile, then every slot and member record
its index lists, in the order they were created, and answers a `PlayerExport`: `userId` and one
`ExportedRecord` per record, `{ id, kind, status, data, reason?, detail? }`. `status` is a union:
`found`, `absent` (the key holds nothing: a slot still being created, a key removed) or `refused`,
with the reason a load or a view would give (`Corrupt`, `NewerData`, `Erased`, `OtherMode`,
`MigrationFailed`), `ReadFailed` for a read that raised or gave no answer, or `Limited` when the
server's read budget is down to what its loads need (`viewRefusal`'s floor): an export never
delays a load. A record this server holds is taken from memory, with no request; any other is
read once, fresh (`getFresh`), and decoded by `decodeView`, so a record another server holds
gives what that server last saved. Nothing is taken, asked or written: an admin command can run
it while the player plays anywhere. The whole call is refused only while the server closes, and
with `MigrationFailed` when the declarations cannot work together (it seals them, as the first
view does).

**Decided: the stored form, not the live value.** "Plain JSON-able tables" rules out the values
the game holds: a serializer decodes into Roblox types (a `Vector3`, a `CFrame`) no JSON encoder takes.
Each slice is therefore given as the next save would write it (`encodeSlices`): decoded from the
record format and migrated to this build's versions, then encoded by its serializer, which the
library already checks is a form a data store keeps (I6). A slice with no serializer is its value.
`data` is a copy, so the caller may change it or encode it at once.

**Decided: slices only.** The zones are the protocol's state, not the player's data: the lock,
the purchase ids (which Roblox holds too), the markers, the index, what is on its way. A game
that counts one of them as personal data reads it in its own slice. The meta of the record (the
owner, the epoch, the writer) is left out for the same reason.

**Decided: a profile that cannot be read lists nothing else.** Its index is the one list of the
player's other records. Finding them without it would mean listing the keys of the player's
store, a tool's job (X4), not a call of a game server. The other records of an export are read
one after the other: a player has a handful, and the read budget check runs before each one.

**The versions, in the port.** The data store port gains two optional calls (`ServiceTypes`):
`listVersions(name, key, minMs, maxMs)`, the pages of `ListVersionsAsync` oldest first, whose
items keep the engine's names (`Version`, `CreatedTime`, `IsDeleted`), and `versionAt(name, key,
atMs)`, `GetVersionAtTimeAsync`. `createRobloxServices` passes both through. The memory world keeps
versions as the bench's fake does (`createBackend`): one per UTC hour of its clock, holding the
last value written in the hour and dated by its first write, and one marked deleted for each
removal, and its `versionAt` sees a version only `VERSION_AT_LAG_MS` (one second) after it was
made, as the service misses a fresh one (section 0); `failNext` takes both calls. The memory
stores of Studio keep no versions, so the port has neither call there and both tools answer
`ReadFailed`: a store that lasts as long as the server has nothing to go back to. The bench's
services offer both over its fake (`createBackend.versionAt`), with the same lag, for the
scenario `restoreWhileHeld` and the simulated real-server case `support`.

**`listVersionsAsync(id, fromMs?, toMs?)`.** `listVersions` reads every page through
`readPagesAsync`, each page tried again after a pause, and answers `RecordVersion`s, `{ version,
createdMs, deleted }`. A page that could not be had after its tries refuses the whole list with
`ReadFailed`: a list with a hole would let an admin pick a time it does not show. Read only.

**`restoreAsync(id, atMs, options?)`.** `restoreRecord` follows X2 step by step:

1. The key as it is now, one fresh read. A key that holds nothing is refused with `Erased` unless
   the operator passes `{ notErased = true }`: an automatic erasure leaves no mark, so only a
   person can say it was not one (X5). This comes first: `eraseAsync` writes the mark, then
   removes the key, and on the service a time after the removal finds the deleted version, which
   holds no value (section 0), so only the key itself can say the record was erased. A key that
   holds the mark is refused by the decode or the load.
2. The version current at `atMs`. When the key was not written after `atMs`, its `UpdatedTime`
   (the service's clock) at or before it, that version is the key as it is now, and the read of
   step 1 is it. Otherwise it is read with `versionAt`, not found by listing: the time is what
   the admin decides on, and `GetVersionAtTimeAsync` answers that (section 0). The service misses
   a version for up to a second after its write: a restore to now, read from the server's clock,
   found no version 3 times in 5 on the real-server suite, so a time after the last write never
   asks it. It is decoded by `decodeView`, so the serializers and migrations of a load bring it to
   this build and a version this build cannot hold is refused with a load's reason (`NewerData`,
   `Corrupt`, `OtherMode`), one that holds the erasure mark with `Erased`, and a time when the key
   held nothing with `Invalid`.
3. A quiet load, as `resetAsync` takes a record nobody holds (31.9): a record another server holds
   is never taken (`Held`).
4. `Busy` when a zone of the record holds value on its way (`inFlight`, the zones a deletion
   checks): the old data does not show the debit of a transfer whose credit is still to come, so
   restoring it would make that value twice. A slice a plug-in reserves refuses it with that
   plug-in's reason, as a reset is refused.
5. The old data in every slice the record holds (`replaceSlices`, now shared with the reset),
   the zones of now kept: the purchase ids, the markers, the index. That is the merge of X2: a
   restore grants no purchase and no marked grant a second time, and a profile keeps the list of
   its slots. The epoch went up with the load. Each slice fires `changed` with no operation.
   Then the release, whose save the call answers.

**Decided: never a record this server holds.** A record held here is refused with `Held` too,
where `resetAsync` goes through the session. A restore replaces the data a player is playing
with, and the old data may lack what the session granted since; the admin releases the record
first (a kick), which makes the step deliberate. A restore through a held session would also
need the zones of a running session to be checked between two of its saves.

**Decided: one record.** A profile and its slots are restored one by one, each at its own time:
the versions of two keys are made at different instants, and no time is "the same" for both.
`restoreAsync` is not a bulk tool either: a run over many players belongs to an Open Cloud tool
that limits itself (X4).

**Decided: the reason for a time with no version.** `Invalid` with a detail, the reason of a value
the store does not accept, rather than a new reason: a match on `Reason` ended by
`exhaustiveMatch` in a game keeps compiling.

## 33. Orders and staged rollouts

### 33.1 Orders: admin, support and refunds (T3, X4, T6)

Designed since version 3 (4.1, 6.3, 11.2, 11.9) and built in the module `orders`. An admin, a
tool or a system (an event reward, a compensation, a code, a refund) asks for a change of a record
it does not hold: the player may be on this server, on another one, or offline.

**API.** `createOrders(store, config?)` registers the plug-in and returns:

- `applyAsync<A, R>(id, orderId, operation: Operation<A, R>, args: A, from) -> Result<nil>`,
  `holdAsync(id, orderId, from)` and `liftAsync(id, orderId, from)`, each yields. `from` is
  `{ by, note? }`. The caller chooses `orderId` (a ticket, an event and a user id, a code); a
  retry sends the same id. The order keeps the operation's name, and the arguments are typed
  against the operation where the call is written (since 2026-12-02; until then one `place` took
  a request table whose literal kind one solver widened, so a game had to annotate it).
- `refundAsync<A, R>(id, purchase, operation, args: A, from) -> Result<nil>`, yields: an `apply`
  order with the purchase in it and the id `refund/<purchase>`.
- `listAsync(id) -> Result<OrdersView>`, yields: one fresh read of the key, the orders pending (those
  not counted done), the refused ones with their reason, and the hold.

**Zones.** Third party: `orders`, order id -> `SupportOrder`
`{ kind, by, operation?, args?, note?, purchase?, seq }`. Owner: `ordersDone`, order id -> order
of arrival among the done, the last 500 kept (the rule of the receipts); `ordersRefused`, order
id -> `{ order, reason, number }`, the last 50; `hold`, `{ order, by, note? }` or absent.

**Write 3** (`orderTransform`, `decideOrder`, 6.3). Pure, run again at every retry of the service:

| Stored value | Decision | Answer of the call |
|---|---|---|
| absent | a record with no owner (epoch 0) and the order | ok |
| not a record, or of a newer format | nothing | `Corrupt`, `NewerData` |
| erased | nothing | `Erased` |
| the id is in `ordersDone` | nothing | `Duplicate` |
| the id is in `orders` | nothing | `Duplicate` |
| 100 orders, or 10 of the same `by` | nothing | `TooMany` |
| otherwise | the order, `seq` one more than the highest of the zone | ok |

Before any request, `checkOrder` refuses an empty id or sender, an `apply` with no operation and
arguments a data store does not keep (`Invalid`), and an order over 2000 bytes (`TooLarge`): with
the quota, the zone stays under a few hundred kilobytes. A cancel is confirmed on a fresh read,
and the call sent again when the key contradicts the cache (6.5). A call that raises answers
`SaveFailed`; its retry answers `Duplicate` when it had landed, which counts as placed.

**The owner applies** (`applyOrders`, `applyOrder`), at `resolveOnLoad` with the zone the load
found, and at `afterSave` of a `Saved` write of a held session with the zone the transform saw,
never with what a cancelled transform saw. The orders go by `seq`, then by id: every server runs
a record the same way, and a hold and its lift keep their order. An order whose id is in memory's
`ordersDone` was applied already and waits for the write that removes it.

- `apply`: `host.apply(session, operation, args, nil, "order")`. The game's `allow` hooks are not
  asked (support decided, A14); `applied` fires with `origin = "order"`. A refund first looks for
  its purchase in the zone of the receipts, and is refused with `NotGranted` when it is not there.
  A reason that passes (`NotConfirmed`, `Busy`, `Closed`, `Closing`, `Limited`, `NotLoaded`,
  `Releasing`: the inbox's list) leaves the order, and every order after it, for the next save.
  Any other reason refuses it: its id goes to `ordersDone` and the order, with the reason, to
  `ordersRefused`, so a tool reads it and it is never tried again.
- `hold`: sets the zone `hold`. `lift`: removes it.

The effect and the id among the done are one change of memory with no yield between, so the next
snapshot carries both. **The merge** keeps the stored `orders` less the ids the snapshot counts
done, the union of the stored and the snapshot's `ordersDone` (trimmed), and memory's
`ordersRefused` and `hold`. So:

- an order to a player who is away is applied at the next load, before `loaded`;
- an order to a record another server holds is applied after that server's next save, and leaves
  the key with the write after it;
- a crash between the apply and the save loses the change with the memory, and the order is still
  in the key, not done: the next owner applies it once. A crash after the save finds it done.

**Decided: a hold blocks moves of value only.** `moveBlocked` answers `OnHold` while the zone is
set, so `canMoveValue` is false and every operation that lowers a total or moves a unique item out
is refused; the game's other changes go on. A hold covers the time of an investigation (a
chargeback, a suspected duplication): freezing every change would lose the progress of a player
who may be innocent, and would need a second kind of refusal in every update of the core for a
need no game has stated. Value leaving is what could hide the evidence (gifts, trades, drops,
spending), and it is what `moveBlocked` already stops for switches and transactions. Support's own
orders go through a hold (the plug-in lets the session it is applying an order to pass): support
is who holds, and a refund on a held record must still land. The change of `canMoveValue` is
announced with the next save, as for a switch (A9).

**Decided: a module, not a call of the core.** Orders need a zone, a merge and the two hooks of a
plug-in, like the inbox; a game without support tools carries none of it. `createOrders` must run
on every server that may hold a record, since the owner is who applies.

**Decided: refused orders are kept, the last 50.** A tool lists them with their reason; past the
bound the oldest go, while their ids stay done for as long as the 500 most recent.

**Built: placing an order from outside the game** (`tools/orders`, `lune run order`). A support
bot, a web service or the refund webhook's endpoint places the same order with no Roblox server,
through the data store entries of Open Cloud (v2, `universes/<u>/data-stores/<store>/entries`),
with the transform a server runs. The choices:

- **Where it lives.** In `tools/` at the root, the place section 2 gives the Lune tools over Open
  Cloud (read, hold, order, restore, erase, sweep), the first of them built: it runs in Lune, never
  in a place, so not under `src`, and neither entry loads it. What it shares with a server stays
  in `modules/orders`: `checkOrder`, `buildOrder`, `orderTransform`, and `answerPlacement`,
  the table of answers `placeOrder` now uses too. The transport, `send`, `redact` and
  `decodeJson` are those of the Open Cloud runner (`bench/cloud`). `tools` is a root of the
  specs, of the analysis under both solvers and of the lints.
- **The port is not `DataStore`.** Open Cloud has no `UpdateAsync`, so the tool runs the
  transform itself (`sendCloudOrder`): a read of the entry with its etag, its user ids
  (`users/<id>`) and its attributes; the pure transform on that value; a write conditioned on the
  etag read (an update with the etag, or for an absent key a creation, which the service refuses
  when the key exists). Never a blind set. The user ids and the attributes are sent back with the
  value, since an update clears those it does not carry (the reference, read 2026-12-02).
- **Conflicts.** A write refused (400, 404, 409 or 412) sends the tool back to a fresh read, at
  most 5 writes (`CloudOrderFormat.WRITE_TRIES`). A refusal counts as a conflict only when that
  read finds the entry changed: refused against the same etag twice, the call answers
  `SaveFailed` at once, so a request the service turns down for good never loops. Every read is
  fresh, so a refusal of the transform (`Duplicate`, `TooMany`, `Erased`, `Corrupt`, `NewerData`)
  is final: no confirmation read as in a server (6.5). A 429 or 5xx on a read is asked again
  (`send`); on a write a 5xx answers `SaveFailed`, since the write may have landed: the retry
  with the same id answers `Duplicate`, as in a server.
- **The same answers.** The checks before any request, the quotas and the size bound are the
  server's (`limits`, defaults of `OrdersFormat`); a store, a key or a universe id that is not a
  plain name is `Invalid`. A record placed from outside is the one a server writes, but for
  `meta.written`: `{ build = "order-tool", server = "open-cloud", place = 0, at }`. A new record
  carries no user id, as a server's placement.
- **The key.** From `--api-key` or `ROBLOX_API_KEY`, sent in the `x-api-key` header and nowhere
  else; every detail quoted from an answer goes through `redact`. It needs read, create and update
  on the universe's data stores.
- **Measured on the real service** (2026-12-02, [`requirements.md`](requirements.md), section 0): an
  update whose etag is stale is refused with 409 and leaves the entry as it was, and `value` comes
  back as the JSON value that was written. A record whose value came back as text would read as
  `Corrupt` and is not written.

Specs: `sendCloudOrder.spec` against a fake of the entries API (`createFakeCloud`): the order
lands as `placeOrder` writes it on the same record of a memory world, an absent record created
as a server creates it, a lost race retried, a bound on conflicts, duplicates pending and done,
a refund, the quotas and checks, `Corrupt`, `NewerData` and `Erased` never written over, a
refusal against an unchanged entry, the key in no answer; `parseOrderArgs.spec`.

**Left.** Orders are not applied by a sweeping tool: a record nobody loads keeps its orders until
a load, a quiet load of a tool included (T4). The order tool lists nothing: reading a record's
orders from outside (`list`) is still a server's call.

Specs: `createOrders.spec` (away, held elsewhere, crash between apply and save), `placeOrder.spec`
(duplicate pending and done, quotas, refusals before any request), `applyOrder.spec` (hold then
lift, refunds, refused orders kept), `decideOrder.spec`, `mergeOrders.spec`; the docs example
`supportTool.spec` and the recipe `adminGive.spec`.

### 33.2 The two-step deployment: what is built, and the choices it made

Built on 2026-12-02 (branch `feat/two-step`): `rollout = "twoStep"` and the write pair of 30.5, as
written there. `ControlTypes.Rollout` takes `"twoStep"`; `writePair` chooses the pair of each slice,
`encodePair` writes a live value in an older pair (the `down` of each step above it, on a copy,
then that pair's serializer entry), `pairSwitch` names the switch, and `encodeSlices` keeps the pair with
each stored form. `schema()` names the switch of each newest pair. `checkMigrations` writes each
loaded sample back in the older pairs and loads it again (`checkWayBack`). The refusals at
declaration (`down` on a move, and on the step after a label a move reads) were built with part 2
(30.13). Specs: `writePair.spec`, `twoStep.spec` (two builds on the memory world, a rollback, a
failing `down`, a slice that holds a move, E10), `checkMigrations.spec`, and the example of the page
"Deploying a format change".

Points section 30 left open, each settled by the smallest choice consistent with it:

- **How the core reads the switches.** The core does not require the switches module: a plug-in
  hook, `Plugin.switchOn(name) -> boolean?`, which the switches module registers and which answers
  nil while the switches cannot be read (before the first read, or stale). One plug-in at most
  answers it. The check "`twoStep` needs the switches module" runs at the seal (30.6), not when the
  instance is created: the module is created on the instance, after it, before the first load.
- **Which switched pair is newest.** The higher migration version first, then the higher serializer
  version. The pairs builds write only grow in both numbers, so any order the pairs of real builds
  allow gives the same answer.
- **Switches that cannot be read.** 30.5 says a stale or unreadable store writes the older pair,
  but with every switch closed the rule "no pair switched on: the newest pair" would write the
  newest. So `switchOn` answers nil there, not false, and a save then writes the pair this server
  last chose for the slice while the switches could be read (kept on the registry), else the pair
  the record held when it was loaded (`Prepared.held`, then the pair of the last confirmed write),
  when this build can write it, else the newest pair. The one case left that writes the newest pair
  is a new player saved by a server that never read the switches.
- **A `down` that fails.** Any failure of the older pair (a `down` or the older serializer entry that
  raises or yields, A12, or a form a data store refuses) writes the newest pair, and the save warns
  and counts `slices.down.failed`. Every later save tries the older pair again, and reports again
  while it fails. A yield in a `down` is such a failure, not a failed save.
- **The numbers of a save** come from the pair of each form it writes; the session keeps the
  numbers of its live values (`Session.versions`, `serializers`, the newest pair), which `info` (A31)
  gives. A form is reused (E10) only in the pair it was written in, so a switch that turns on makes
  the next save encode the slice again, and a renewal in the same pair writes the same bytes.
- **Not moved by the rollout**: `exportAsync` (X5) gives the stored form of the newest pair, "at the
  versions of this build" as its contract says; the size checks of E7 measure the newest form; the
  unlocked mode (C3) writes only the slices a session changed, so a switch that turns on does not
  rewrite an unchanged slice there.
- **The way back in `checkMigrations`.** "The previous pair" is taken as every pair the history
  shows a build wrote: the serializer number and the version of each kept `v<m>.json` of the slice, but
  the newest pair and the pairs this build cannot write. A rollback may meet any of them. The value
  is written in that pair, through the game's JSON, and loaded again with `prepareLoad` on a record
  that holds that slice alone, and must come back the same.
- **The bench**: a build of the test game says how many entries of the bench's serializer list
  (`coreSerializers`) it declares and its `rollout`, and a migration of the game declares a way back
  when the game has one (`migrationDown.<name>`). A server of a `twoStep` build runs the switches
  module, its channels on by default (`createCoreSwitches`), and the tool `rollOut` (capability
  `twoStep`) switches the pairs of a build on from its `schema()`, or rolls it back to another
  build. The scenario `twoStepRollout` (docs/bench.md, "The two-step deployment") runs the old
  build, pair (1, 1), and a new one that appends a serializer entry and the step `season` with its way
  back, pair (2, 2), side by side through the switch off, on, the old servers drained and a
  rollback; the check `checkTwoStep` judges it, and E1 accepts a save stored in an older pair
  through the ways back (`olderPairs`). The sweep of the rest pass declares the build a tool
  rolled out last (`deployedBuild`), not the default build, which cannot read a record stored in
  (1, 1). The other scenarios keep `rollout = "atOnce"`:
  `sliceRenamedDuringRollout`, `rollbackAfterPartialMigration` and `placesPublishedApart` keep
  what they measured.

### 33.3 Times on the service's clock: what is built, and the choices it made

Built on 2026-12-02 (branch `feat/times`): item 31 of [27.1](#271-work-for-version-8), the time
away of A20 as 29.5 wrote it, on top of the zone `meta.clock` that A31 built (32.2). Nothing is
stored twice: the zone keeps the count of sessions of A31, and gains `ownerWrite`. A first build also kept the epoch of the session that made the owner write
(`clock.epoch`); the owner dropped it on 2026-12-02, see the end of this section.

```luau
-- RecordTypes
export type Written = { build: string, server: string, place: number, at: number, owner: boolean? }
export type Clock = { sessions: number, holder: ClockHolder?, ownerWrite: number? }

-- RecordInfo (A31) gains
loaded: number?, -- the service's stamp of this session's acquiring write, in seconds
lastOwnerWrite: number?, -- the stamp of the last owner write before it
awaySeconds: number?, -- loaded - lastOwnerWrite, floored at 0
```

- **The fold is a step on the stored value** (`foldClock`, pure). It reads the value the service
  gives a transform and its key info, and returns a copy whose `meta.clock` holds the stamp
  when `meta.written.owner` is true; anything else comes back as it is. Each call of
  `UpdateAsync` on a record runs it first and hands the folded value to the transform: write 1
  (`acquireRecord`), write 2 (`sendSave`), the deposit and the order (`depositTransform`,
  `orderTransform`), the fence of a deletion (`fenceRecord`) and the repair (`repairCorruptRecord`).
  The tools' reset, erase and restore go through a quiet load and write 2, so they fold there.
  The order tool over Open Cloud (`tools/orders`) runs `orderTransform` on the entry it read, so
  it folds too: `readEntry` gives its key info the `revisionCreateTime` of the entry
  (`readCloudTime`), and its stamp says `owner = false`. A stamp of 0, a key info with no time,
  folds nothing: a tool that cannot read the time leaves the clock as it was, within the bound of
  a third party's write (one renewal period). `foldClock.spec` scans `tools` as well as `src`.
  Folding the stored value, not inside each pure transform, kept their signatures and their specs:
  the transforms carry the zone as they carry any zone. `foldClock.spec` lists every call of
  `UpdateAsync` under `src` with the file whose transform folds, or why its key is not a record,
  and fails on a call it does not list: a new transform cannot forget the fold.
- **Only write 2 of a player's session is an owner write.** `stampWritten` stamps `owner = false`;
  `saveTransform` stamps `input.owner`, which is true for a player's load and false for a quiet
  one. The fence and the repair, which copy a stamp of the stored value, set it to false.
- **A quiet load changes nothing of the fold.** A tool's quiet session (a reset, a restore, an
  erasure) takes an epoch, but its saves are not the player's: `clock.ownerWrite` stays the
  player's last owner write, and the next player load tells the time away from it.
- **No `timesOf`, no module.** 29.5 proposed `timesOf(id) -> Times?`, and the owner had set the
  times aside as "a module for later". A module would cost something here: the fold must run in
  every transform of the core, and the stamp of the acquiring write and the folded clock exist only
  inside write 1, so a module would need a new hook of the core to read them. And `Times` would
  repeat `created` and `sessions`, which `info(id)` (A31) already gives. So the three new facts are
  fields of `RecordInfo`, read with no yield from the session, and a game that does not use them
  pays one table field per session.
- **When it is nil.** A first session (no owner write folded), a quiet load, the `unlocked` mode (it makes no acquiring write
  and no owner write; its saves stamp `owner = false`), and a view: a view acquires nothing, and
  the time away is a session's.
- **An adopted acquisition** (write 1 landed and raised, E2) is found on the next fresh read: its
  `ownerWrite` is the one its own write 1 folded, and
  `loaded` is the `UpdatedTime` of that read, which is the stamp of write 1 unless a deposit
  landed since; it is then later, so the time away can only grow, by the time of the retry.
- **The bound.** Over the true time away by one renewal period at most after a crash, never under.
  It is longer while the saves before a crash failed: the last owner write that landed is older.
  The game is told so on the page "Sessions and the lease".
- **The repair keeps the clock of the key** when the key still reads as a record: the count and
  the fold there are newer than those of the copy that was fixed.
- **`RecordFormat.FORMAT` stays 2**: the zone and the flag are new fields that an older build
  carries or ignores.

**Proofs.** `timeAway.spec`: a release and a load on servers an hour ahead and an hour behind tell
the service's gap; a deposit while away does not shorten it; a crash leaves it over by at most one
renewal period, never under; a first session answers none; a tool's quiet session neither counts nor shortens it; an acquisition that landed and
raised counts once and tells its time away. `foldClock.spec`: the fold, the carry, the deposit and
the order fold and are no owner writes, and the list of every `UpdateAsync`. A fold that copies the
stamp of a third-party write fails four of the six specs of `timeAway.spec` and the scenario. The
completion case `info.away` under both solvers. **Bench**: the capability `awayTime` of the core
adapter; the test game puts what `info` says on its `loaded` event; `checkAwayTimes` judges each
load against the commits (the last commit that changed `lastSession` before the acquiring write),
on the scenarios that record `awayWatch`; scenario `awayTimeSkewedClocks` (servers an hour apart,
gifts to players who are away, a crash), 10 seeds clean, 401 loads. **Real service**: the
measurement `keyInfoInTransform`, three rounds after `staleCacheCommit` on the key the runner
writes (its rounds went from 120 to 150): the key info of the cached read, of every run of the
transform and of a fresh read must agree with the counts (one `Version`, one count; a later count,
a later `UpdatedTime`), and `CreatedTime` must survive a write that returns no key info. It runs
with the suite on the next push to main; a run where the key info belongs to another value closes
the feature until 6.5 has an answer.

**The epoch of the clock was dropped** (owner, 2026-12-02). 29.5 stored `clock.epoch`, the epoch of
the session that made the last owner write, to detect a build older than A20 writing between two
sessions, whose missing stamp would make the time away wrong. That never happens: no game is in
production, every game starts from empty data stores, and a stored field needs a real case. Removed:
the field, its fold in `foldClock`, its read in `readClock`, the move of the epoch by a quiet load
(`countSession`), the comparison in the acquire path (`lastOwnerWrite` now answers the stamp of the
last folded owner write, nil on a first session or when `ownerWrite` is nil), and the older-build
case of `timeAway.spec`. Kept: `meta.clock.ownerWrite` and `written.owner`, since a third-party write
while the player is away must not shorten the time away. A record written with the field still
reads: the unknown field of a zone is ignored.

**Left.** 40 seeds of the scenario; the measurement on the real service (`keyInfoInTransform`).
The field `revisionCreateTime` of an Open Cloud entry was measured on 2026-12-02 (section 0 of
the requirements).

## 34. The shared mode

**The server path with no player (`apply`, a global counter) was removed 03/12 by the owner**: a
shared value is written through a player's record (`applyFor`), and only `forgetAsync` keeps
the server path inside the module. What follows on `apply` is history.

Requirement P6, deferred since version 1 (29.7). Data several servers write at once with no
single owner: a guild (its members, its bank), a global counter (eggs hatched), a custom
leaderboard, the pot of a world event. Version 8 moved world state, a player's part of a world
and the reading of an absent player elsewhere (a `session` world record, a member record, a view),
so what is left is small, and this section keeps it small: three uses, one key per shared value,
no new protocol for ownership.

### 34.1 The shape

A shared value is **one key that every server writes with `UpdateAsync`, through operations run
inside the transform** on what the key holds, never on what a server read before. There is no
owner, no epoch and no lease on the shared key: the service serialises the writes of one key
(a write commits only if the key was not written since the transform read it, section 0, Q8), so
two servers can never both spend the same coin of a bank, and an operation needs no lock to see
the current value. What the shared mode adds is what makes that safe under the faults of the
bench:

- **Applied once.** A write that landed and raised, a frozen server's write that lands late, a
  retry: each operation carries `(writer, seq)`, and the key keeps, per writer, the last `seq` it
  applied. A replay is answered from that log and changes nothing (34.4).
- **Value under the player's lease.** Value enters or leaves a shared value only paired with a
  change of a player's record, which the player's `session` holds (P1 to P3) and which moves value
  only while its lease is confirmed (P2). The change of the player's record and an intent are one
  change of memory, the intent is sent only once a save carried it, and its answer is applied to
  the record once (34.5). This is the "intent in the player's own record first, then the shared
  key" of 29.7.

**Why no lease on the shared key.** P6 asked for "a short lease per key, so value never leaves
two servers at once". That lease protects a value a server holds in memory and spends from
there. The shared mode never spends from memory: a withdrawal is decided by the transform, on the
value the key holds at the instant it commits, and a refusal (not enough coins) is decided there
too. A lease would cost a holder, a takeover wait (P3) and a release on every server that touches
a guild, for nothing the transform does not already give. The lease that matters is the
player's: the coins that leave a player for the bank leave a record held under a confirmed lease
(P2), exactly as a transfer does (T1).

**Convergent, not last writer wins.** An operation is a pure function of the current value and
its arguments: `bank += amount`, `members[id] = true`, `count += 1`. It need not commute with
the others, since the service applies them one at a time; it must be written as a change, never
as "set what I read", which is the lost update this mode exists to avoid. Nothing is ordered by a
clock: the order is the order of commits, and each value carries a logical `version`, one more at
every write, which the log of writers is bounded by (34.4). A map of "last writer wins" is an
operation that compares a version the game keeps in the value, never a date (lessons of
server-sync, P6).

### 34.2 The API

A module, as the inbox is, because the player half lives in a zone of the player's record and
the plug-in interface (11.1) already gives what it needs: a zone, `afterSave`, `resolveOnLoad`,
`host.apply`, `beforeClose`.

```lua
type Guild = { bank: number, members: { [string]: boolean } }
local guilds = Kura.createShared(store, {
    kind = "guild",                          -- the store: one per kind (34.3)
    default = { bank = 0, members = {} } :: Guild,
})
-- On the handle, where T is known: no annotation on `guild` or `args` (9.4).
local deposit = guilds.operation({
    name = "Guild.deposit",
    run = function(guild, args: { amount: number })
        guild.bank += args.amount
        return guild, nil
    end,
})
local withdraw = guilds.operation({
    name = "Guild.withdraw",
    run = function(guild, args: { amount: number })
        if guild.bank < args.amount then
            return nil, "Poor"                -- refused: nothing changes
        end
        guild.bank -= args.amount
        return guild, nil
    end,
})
-- The side of each on the player's record: operations of the player instance, same arguments.
guilds.withPlayer(deposit, { take = takeCoins, giveBack = giveCoins })
guilds.withPlayer(withdraw, { give = giveCoins })
guilds.forget(function(guild, userId) guild.members[tostring(userId)] = nil return guild end)

guilds.applyFor(player.UserId, guildId, deposit, { amount = 50 })  -- Pending<nil>, never yields
guilds.apply("eggs", hatched, nil)                                    -- no player: the server writes
local guild = guilds.read(guildId)                                    -- cached, frozen, never yields
local fresh = guilds.readAsync(guildId)                               -- Result<T>, yields when stale
```

- `operation({ name, run })`: `run` is pure and never yields (A12), on a private copy, as an
  operation of a slice. Nil refuses, its second result is the `detail` of the `Refused` (it must
  be storable: it is kept in the key for a replay).
- `withPlayer(operation, { take?, give?, giveBack? })`: the side of an operation on the player's
  record, operations of the player instance run with the same arguments: `take` with the intent,
  in one change (a move of value out of the player, refused unless `canMoveValue`), `give` once
  the shared write applied, `giveBack` once it was refused. A call of its own rather than fields
  of `operation`: LuauSolverV2 types no parameter of `run` when the same table holds a field read
  from a local (`take = game.spend`), measured with luau-lsp 1.69.0 (requirements, section 0).
- `applyFor(id, sharedId, operation, args)`: the player path (34.5). Exactly once, across
  crashes. Settles `done` when the shared write applied and `give` ran; `failed` with `Refused`
  and the operation's detail, or with the reason `take` answered; `unresolved` with
  `SessionEnded` when the session ended first (the next load of the record finishes it).
- **Removed 03/12** (history): `apply(sharedId, operation, args)`: the server path, for what no player owns (a counter, an
  event pot fed by the server). At most once: an operation still queued when the server crashes
  is lost, and one that was sent may or may not have landed. An operation with `take`, `give` or
  `giveBack` raises there: value never enters a shared value from nowhere.
- `read(sharedId)`: the value this server last saw, frozen, nil when it never saw the key.
  `readAsync(sharedId)`: the same when seen less than `readSeconds` ago (30), otherwise one read
  without the cache (`getFresh`), shared by every caller in flight. An absent key reads as the
  default: a shared value has no creation, the game keeps existence in the value if it needs it.
- `forget(fn)` and `forgetAsync(sharedId, userId)`, `eraseAsync(sharedId)`: erasure (34.8).
- Options: `kind` (letters, digits, `_` and `-`), `default`, `maxBytes` (the bound of the value,
  100 000 bytes), `maxWriters` (the bound of the log, 1 000), `flushSeconds` (the least time
  between two writes of one key by one server, 6), `readSeconds` (30), `maxPending` (operations
  waiting per key on a server, and intents per player and kind, 200 and 20). An unknown option
  is refused (C2).

An `unlocked` instance refuses the module, as every module that moves value (C3, 18.2).

### 34.3 The stored form and the name

The store is `<storeName>.shared-<kind>` (11.7, through `buildName`), the key the id the game
gives, built as a world's key (`w<id>`). The stores of a shared kind follow the store name of
the instance, so a change that renames the profile store renames them too, and the manifest (N5) watches the
profile store for both.

```
{
    shared = 1,                 -- the format: neither a session nor an unlocked record
    version = 42,               -- one more at every write that changed the value or the log
    data = { ... },             -- the game's value, as stored (no serializer)
    writers = {                 -- the log: per writer, the last seq applied, the version it
        ["8f0c..."] = {         -- wrote at, and the refusals of its last write by seq
            seq = 17, at = 41, refused = { ["16"] = "Poor" },
        },
    },
    floor = 12,                 -- the highest `at` of a writer the bound evicted
    erased = nil,               -- true once erased (34.8): no data, every write refused
}
```

Writers are random ids (a GUID per instance and kind for the server path, a GUID kept in the
player's zone for the player path): the key names no player through the log. The value has no
serializer and no migration: a stored value is filled from `default` for the fields it lacks
(`fillFromDefault`) and validated by the validator inferred from `default` (`inferValidator`), as
a slice with no serializer. A change of shape that is not an added field is a new kind.

### 34.4 The write: one transform per key, the log of writers

A server keeps, per key, the operations waiting to be sent: those of its own writer and the
intents of the players it holds whose save carried them. One `UpdateAsync` carries all of them,
grouped by writer, each with its `seq`, its operation's name, its arguments and `seen`, the
version this server had seen of the key when the operation was made. The transform
(`sharedTransform`, pure) walks the writers in a fixed order and, for each operation in `seq`
order:

1. `seq` at or below the writer's `seq` in the log: applied before. Its answer is the refusal the
   log holds for it, or applied. Nothing changes.
2. The writer is not in the log, the operation was sent before (a retry) and `floor` is above its
   `seen`: it may have landed and its writer been evicted since. Its answer is `Unknown`, it is not
   applied, and the game is told (`unresolved`). The bound makes this need `maxWriters` other
   writers between a write and its retry: it is reported, never guessed.
3. Otherwise `run` on a copy of the value, with the size and validator checks of a slice: a
   refusal, a raise (`Raised`, with the stack), a value that is not storable or valid (`Invalid`)
   or too large (`TooLarge`) refuses this operation alone, and the next one runs on the value as
   it was.

The writer's entry then holds the highest `seq` of the call, `at` the new version, and the
refusals its owner may still ask for: every call carries `ack`, the highest `seq` whose answer
the writer keeps for good (for a player, the intents below the lowest one a saved snapshot of the
record still holds; for the server path, every answer it settled), and the log forgets the
refusals at or below it. Without `ack`, an intent answered `Refused` in memory, then a new intent
sent after a save that still carried the first one waiting, then a crash, would read "applied"
at the next load: the refusal would have gone with the second call.
When the log has more than `maxWriters` entries, the oldest by `at` go, and `floor` keeps the
highest `at` evicted. A call where every operation was answered from the log writes nothing (the
transform cancels); a cancelled transform may have read this server's cache (6.5), but the cache
only ever shows a past value, and an operation applied in the past is applied now.

**Sending.** One write in flight per key and server; the next one leaves `flushSeconds` after the
previous one left, with everything that waits then (a burst of a hundred deposits on one server
costs one write). The first operation on a quiet key leaves at once. A failed call (`Failed`,
`Unknown`, a throttle) keeps the operations, marks them sent, and is tried again after a
back-off (`nextBackoff`, from `flushSeconds` to 60 s), so an outage costs one attempt a minute per
key and server. The write draws on the server's `UpdateAsync` budget, and waits while that budget
is below the floor the saves of the sessions keep (E3, `BudgetFormat`): a shared key never delays
a player's save. A confirmed call settles each operation and puts the value it wrote in the cache
of `read`.

### 34.5 The player path

The zone `shared.<kind>` of the player's record (an owner zone: memory wins at the merge):
`{ writer = <GUID>, next = <seq>, intents = { [seq] = { key, operation, args, seen } } }`.

1. `applyFor` refuses at once, changing nothing: `NotLoaded`, `NotConfirmed` (an operation with
   `take`, while value may not leave), `Limited` (`maxPending` intents), `Invalid` (arguments a
   data store refuses), what `take` answers. Otherwise, in one change of memory: `take` runs
   (`host.apply`, origin `debit`), and the intent joins the zone with the next `seq`. A save is
   asked for at once.
2. Once a save that carried the intent is `Saved` (`afterSave`), it joins the queue of its key.
   Never before: an intent a crash lost was never sent, and the coins `take` took were lost with
   it, in the same write.
3. The answer, while the session is held, is applied in one change: `give` (origin `credit`) or
   `giveBack` (origin `credit` too: no `allow` hook refuses it), and the intent leaves the zone.
   The next save carries both. A crash before that save loses both, and step 4 does them again.
4. At a load (`resolveOnLoad`), the intents the record holds join the queue as retries (they may
   have been sent by the server that held the record). The log answers them as step 1 of 34.4
   does, and step 3 applies the answer once. A load does not wait for them: the player plays, and
   `give` lands a round trip later.
5. A release writes the intents still waiting; its `afterSave` sends those not sent yet, so a
   deposit reaches the bank even when the player leaves at once. Their answer is applied at the
   next load of the record.

Why `ack` is enough: a player's intents are sent only after a save carried them, by the server
that holds the record, and `ack` comes from what a saved snapshot holds. A server that held it
before and lost it (P1) may replay an older call with an older `ack`, and read "applied" for an
intent the log forgot; the change it makes then is in its memory only, which its writes can
never save (P1). The record the key keeps is answered by its holder.

### 34.6 Faults

| Fault | What happens |
|---|---|
| Conflict (two servers write the key at once) | The service runs the transform again on the new value; the transform is pure, and the log answers what the first run applied |
| Throttle, `Failed` | The operations stay queued, the call is tried again after a back-off |
| A write that lands and raises (`Unknown`) | The retry finds the writer's `seq` in the log: answered, not applied again |
| Frozen server | Its write in flight lands when it lands, its retry is answered from the log; its players' records are taken elsewhere, and `take` is refused once its lease lapsed (P2). Its intents are carried by the new holder, from the record |
| Crash | Server path: what was queued is lost, what was sent landed once or never. Player path: the intents are in the record, finished at its next load |
| Outage | Operations wait, bounded by `maxPending` per key (`Limited` beyond), tried once a minute; a player's intents wait in the record |
| Shutdown | `beforeClose` sends what waits, within the plug-in's few seconds; the releases then write the intents still waiting |

### 34.7 Budget and size

Each server writes a key at most once every `flushSeconds`: with 50 servers on one guild, about
eight writes a second on the key at the worst, and conflicts cost the service reruns, not this
server's budget. The documented limit of writes per key (4 MB a minute) is unconfirmed (section
0): a value is bounded by `maxBytes` (100 000) and the log by `maxWriters` (about 60 bytes an
entry), so a key stays under 200 KB. What one key cannot carry (a guild of thousands, a counter
written by every server every second) is the game's to split: several keys, one per shard, each
its own `sharedId`, read and added by the game. Reads cost one `GetAsync` per key per
`readSeconds` on a server that asks.

### 34.8 Erasure (X5)

A shared key names no player but in the game's value (a member list, a leaderboard). No erasure
template can name it (its key holds no user id, section 0), so it goes through the webhook path
of X5: the game's handler calls `forgetAsync(sharedId, userId)` for the keys the player's record
names (read before the record is erased), which runs the `forget` the kind declared, as an
operation of the server path, and waits for its answer; then `eraseAsync` of the player. The
intents of the player's zone go with the record. `eraseAsync(sharedId)` empties a whole key (a
disbanded guild): the key keeps `{ shared = 1, erased = true, version }`, every later write is
refused with `Erased`, and its versions expire after 30 days (section 0).

### 34.9 What it does not do

- No value moves between two shared keys, and none leaves a shared key but to a player's record.
- No push between servers (no MessagingService, P5): a server sees another's write at its next
  write or read, at most `readSeconds` later for a read.
- No serializer, no migration of a shared value; no ordered leaderboard service (a top list is an
  operation over a bounded value).
- Not for a world's state (a `session` world record, T4) nor for reading another player (a view,
  A17).
- The server path is at most once: a game that must count every event across crashes sends it
  through a player's record (`applyFor`).

**Credits.** The intent first in the owner's record, sent after its save and applied once by a
sequence number, is the inbox's own (11.3). The per-writer sequence number answered from a log
is the delivery of operation-based replicated data types (Shapiro et al., 2011), here with the
service as the one replica. The owner's research notes were not reachable from this worktree:
no idea of another library's code is taken here.

## 35. Kura: the owner's API decisions of 2026-12-02

A breaking change before 1.0, decided by the owner: no game ships on the library, so there is no
compatibility layer, no deprecated alias and no guard for older builds. Each decision is one
commit, green on its own.

### 35.1 The name

The library holds any data, players, worlds, regions, indexes, not only players: it is **Kura**.
A game requires the module `Kura` and builds a store with `Kura.createStore(config)`, which
replaces `createPlayerData`; the public type is `Kura.Store`, beside `Kura.Slice<T>`,
`Kura.Result<T>` and the others, and the docs name the instance `store`. Words about players stay
where they are about players (`bindPlayers`, `forPlayer`, user ids). Internal names follow
(`KuraTypes.luau`, `createStore.luau`, the bench adapters `kura*`, the log prefix `[kura]`). The
site and the README are titled KuraStore. The repository name and its URLs are left for the
coordinator, who renames the repository later.

### 35.2 One store name, used as is

> **Historical.** The `testers` override and the manifest are removed since.

`storeName` is required and replaces `game`, `dataVersion`, `environment`, `place` and
`testRun` (11.7). The main store has that name, every other store of the instance derives from it
in `buildName` as `<storeName>.<kind>`, and `resolveContext` refuses at creation a name too long
for its longest derived name, `<storeName>.quarantine` (39 characters at most). There is no
default, no automatic Studio suffix and no refusal of Studio on a live name: Studio safety is the
game's concern, which it states in the name (`storeName = if RunService:IsStudio() then
"PlayerData-studio" else "PlayerData"`). The realcore suite builds its own store name with its
run id (`coreStoreName`), and the Studio layer with its run and scenario.

**Names the game chooses** (decided 2026-12-02). `.quarantine` alone took eleven of the fifty
characters. `createStore` takes `storeNames = { world, quarantine, own }`, each the full name of
that store used as is, with the characters of `storeName` (so never a separator); a kind left out
keeps `<storeName>.<kind>`. `storeOf` is the one place that picks the chosen or the default name,
for `buildName` and for `parseName`, which reads a chosen name back only when it is given the
context (`parseName(name, context)`): the kind comes from the names of the context, never from a
suffix. The own store keeps its tester and user id after the chosen start (`o.tqa.u<id>`), so one
data store template still names every store of a player, and `generateErasureTemplates` takes
the chosen names by store name, since the manifest lists only the main stores. A module's store
takes a `storeName` in the module's configuration (switches, transactions, a shared kind),
through `host.storeName(kind, chosen)` (`claimStoreName`), which refuses a name another store of
the instance has. `resolveContext` refuses two equal names and a name equal to `storeName`;
`checkDerivedNames` checks every derived name at `createStore` in its longest form, the own store
with the longest tester name of `testers` and a twelve-digit user id when kinds are declared, and
lists every name too long with the option that shortens it. A chosen name does not follow a
change of `storeName`: a game that names its Studio store apart names its derived stores apart
too, which the docs say.

- **`testers` is kept**, with its `tester` field only: it isolates one account under its own
  user id on a live server, which neither a new store name (every player) nor `freshOnJoin`
  (every player who joins) does. Its `dataVersion` field went with the data version.
- **A reset is a new store name.** The manifest moved to the fixed store `kura.manifest` and lists
  the names apart for live servers, Studio and the test world (the environment of
  `readEnvironment`). On a live server a name absent while others are listed fails the start until
  `acknowledgedReset` names the new store name (a string); Studio and tests report and go on, and
  their names never stop a live server. A second store of one game (a settings store, a store per
  place) is a new name too and is acknowledged the same way, at its first live start.
- **A negative user id** (a Studio test player) is accepted when the server is Studio, read from
  `isStudio` and no longer from a naming environment.

### 35.3 A read-only storage

`storage = "readOnly"` joins `"auto"`, `"roblox"` and `"memory"` (A18). It is a data store port,
`createReadOnlyStores`, so the session protocol does not change: the first call on a key reads it
once from Roblox with `getFresh` and puts a released copy of it (`releasedCopy`: no holder, no
lease, no release request) into memory stores of the instance; every call after that, the lease,
the saves and the release included, goes to those memory stores. A record a live server holds
therefore loads at once, that server is never asked for it, and nothing is ever written to
Roblox. Changes live in memory and are dropped with the server. Listing versions and reading one
are reads and go to Roblox. It is refused on a live server, as `"memory"` is: the changes of its
players would be lost. `"memory"` stays in-process tables, so every Play starts from the
defaults; the docs say so.

### 35.4 A fresh start on join (removed 03/12, owner: `freshOnJoin`, the `handoff` mark, `dropHandoff`)

`freshOnJoin` (A34), an option of the instance, off by default: a player who **joins** starts from
the defaults of every slice of the store, and what they do is **kept across teleports** between
the game's servers. The game decides where, typically a test place that shares the store of the
live places: `freshOnJoin = game.PlaceId == DEV_PLACE_ID`.

**Telling a join from a teleport.** `TeleportData` comes from the client and proves nothing (N2),
so the record says it. The write of a teleport (E9) is a release: when `releaseReason` is still
`Teleported`, `saveTransform` marks the released owner `handoff = true`. Any other release (a
departure, a release asked for meanwhile, the shutdown, a request from another server) leaves no
mark, and write 1 of the next owner writes a new owner with none, so the mark lives from the
teleport's write to the next acquisition. A teleport that fails after its release
(`SendFailed`, `TeleportInitFailed`, an unknown write that had landed) is loaded again here and
finds the mark: the player stays, nothing is cleared.
A release asked for while the write of a teleport is away (the player left, the server closes)
keeps the player here, whatever that write answers. When that write released the record with the
mark, the release that follows it in the lane sends one more write, `dropHandoff`: it removes the
mark if the key is still the record this session released, free, at the same epoch (2026-12-03,
found by the bench, `teleportFreshOnJoin` seed 33: the player left as the teleport began, and
their next join kept the data of the visit). A call that fails leaves the mark, counted
(`teleport.markKept`) and warned. The same write follows every other path that ends a teleport
that sent nobody without loading the record again here (2026-12-03, the independent review before
1.0 and its spec): a write of the teleport that answered Unknown but landed, found in the key by
the release (which writes nothing) or by the save of `resolveTeleport` for a player who left, and
a call to teleport that raised for a record that could not be loaded again. It goes out only when
a write of the session carried the mark (`handoffSent`), once, and a release that wrote an owner
with no mark clears that. The shutdown waits for it (E4, `context.trailing`).

**Clearing.** `freshRule` decides the rule once per load, `freshStart` applies it inside write 1,
in the branch that takes the record only (never a record another server holds, never the write of
a release request): the record taken has no slice, no migration version and no serializer version, so
every declared slice starts from its default and slices of other places go too. The key is
written cleared by write 1 itself, so a crash right after loses nothing the player did. The zones
of the modules stay (purchases granted, transfers, transactions, orders): they are facts of the
record and clearing them would break exactly once. A quiet load (a tool's) and a world record are
never cleared, and a record refused at load (`Corrupt`, `NewerData`) is still refused.

**Slots and member records** (N7) are records of their own, loaded later and maybe on another
server. The profile cleared on a join names its visit in the zone `meta.fresh`, `{ visit }`, the
session id of that load, which teleports carry. A slot or a member record loaded while this server
holds the profile of its player is cleared unless its own zone names the same visit, and then
names it: a slot reset in the first place of a visit keeps what the player did in it after a
teleport, and a slot from an earlier visit starts fresh. Loaded with no profile held, or with a
profile that did not start fresh, it is kept: its visit is unknown.

**Limits.** A teleport whose player never arrives and who leaves the departure before
`TeleportInitFailed` leaves the mark: that player's next join keeps the data of their last visit,
once. Write 1 does not compare the time of the release with its own clock (no duration is ever
computed across clocks, A20). `mode = "unlocked"` is refused with the option at creation: it has
no write that takes a record.

Specs: `freshStart.spec` (the rules, pure), `freshOnJoin.spec` (a join clears, a teleport keeps,
a failed teleport reloads with the data, a slot follows the profile's visit, a quiet load clears
nothing), `saveTransform.spec` (the mark on a teleport's release only). Scenario
`teleportFreshOnJoin` of the bench.

### 35.5 `exhaustiveMatch` leaves the entry

The entry exports what a game cannot write itself. `exhaustiveMatch` is three lines, so it left
the entry: the library keeps it in `src/libraries` for its own matches, and the page
[Reasons](reference/reasons.md#handling-a-reason) shows the helper a game copies where it matches
on `result.reason`.

Since 2026-12-02 `exhaustiveMatch` stays internal and the sorting of the reasons is public:
`Kura.advice(reason)` (`src/advice.luau`), so that page shows the call and no helper to copy.

### 35.6 Serializers

A codec is the word of a specialist; a game developer looks for a **serializer**, the word Roblox
and most libraries use. The slice field `codec` is `serializer`, and its two functions are
`serialize` and `deserialize` (they were `encode` and `decode`):
`serializer = { serialize = fn, deserialize = fn }`, or the append-only list of them of 30.2
when the format of a slice changes, with the same rule (the position is the version, the last
entry writes, an entry is never edited). The combinators are `Kura.serializers.record`, `array`,
`map`, `bytes`, `compact` and `plain`; the types are `Kura.Serializer<T>` and
`Kura.AnySerializer`; the recipe page is "Serializers for Roblox types".

Every name follows, stored ones included, since no game ships on the library and games start from
empty data stores: the record keeps `meta.serializers` (five bytes more than `meta.codecs`, only
in a record where a slice has a serializer), the switch of a pair is
`schema.<slice>.serializer<c>.v<m>`, and the snapshot test keeps `serializer<n>.json`. There is no
alias and no reading of the old key: a record an earlier build wrote is not converted, as for the
record format 2 (30.12). Internal verbs keep their names where they mean the whole write of a
record (`encodeSlices`, `encodePair`, `decodeView`), and the JSON encoder of the services stays
`encode` and `decode`.

### 35.7 Valuables

`total(name, measure)` and `uniques(list)` left the slice handle for one optional field of the
slice definition, `valuables`, a table of names to pure functions of the slice's data:

```luau
local bag = store.slice<<Bag>>({
    key = "bag",
    default = { coins = 0, swords = {} },
    valuables = {
        coins = function(data) return data.coins end,
        swords = function(data) return data.swords end,
    },
})
```

Put in `valuables` what a player can buy, trade or lose; leave everything else out.

- **Two kinds, fixed at the declaration.** A function that gives a number is an *amount*: lowered
  only through an operation (A3), a change that lowers it is gated while value cannot move, and
  audit counts it. One that gives a set of ids `{ [string]: boolean }` (the ids set to true are
  held) holds *unique items* (I1): none dropped without an operation, none held by two valuables
  of the slice. `declareValuables` calls each function once on the default, through the yield
  check (A12), and what it gives fixes the kind; `measureValuables` raises when a later call gives
  the other kind, or a value of neither, and when one id is held under two names of the slice.
  It runs inside the game call of the change, so the raise refuses it with nothing kept.
- **A name adds up across slices.** The registry keeps the kind of each name
  (`valuableKinds`), and a slice that declares a name with the other kind is refused. What moved
  is reported by name: `deltas` and `balances` for the amounts, as before, and `uniquesIn` and
  `uniquesOut` now map each unique valuable to the ids that came in and went out, sorted. Audit
  events carry the same maps, and `applyAll` still nets the amounts by name and the ids across
  slices, so an item that moves from one slice to another under one name has not left. A module
  that carries ids from one record to another (the inbox) merges the lists (`mergeLists`) and
  keeps its stored form, a flat list of ids.
- **Declared with the slice, so never late.** The old handle calls had to come before the first
  load; a field of the definition cannot come late, and the seal sees the kinds when it checks
  that a move into a slice with an amount declares its `totals` (S6). An `unlocked` instance
  refuses a slice with `valuables` (C3).
- **`perItem` is kept, for its cost alone.** On an inventory of 2,000 items a full pass costs
  235 µs on a live server and 36 µs with the cache per frozen item (section 0); an amount summed
  over items is still written `perItem(items, count)`, now inside `valuables`. A set of ids has
  no helper: it is built whole at each call, as `uniques` was.
- **Typing.** This is the one function of a slice's data that is not a method of its handle
  (A16), and the measures of section 0 shape it. A valuable is typed `(data: T) -> any`, with the
  kind checked at run time: under the old solver a function annotated `-> number`, inline or
  named, is not taken for `-> number | { [string]: boolean }` in a table given to a generic
  call. `data` is typed under both solvers when the call names the slice's type,
  `slice<<T>>({ ... })`; with no type named, LuauSolverV2 failed to solve such calls in several
  specs of this repository, the error sometimes on a later `slice` call of the same file, while
  one call alone in the completion fixture analysed clean (`valuables.untyped`). The docs
  therefore write `slice<<T>>` for every slice that has valuables.

## 36. Trades across instances

Owner's decision of 2026-12-03 (option B of mission 146's proposal), widened the same day to any
number of instances: a game keeps players, worlds, and whatever stores it adds (chests, loot
tables, guild banks) in instances of their own, and still moves value between them all or
nothing, in one call. Requirements T2, T4, T6, A6.

### 36.1 What a game writes

```luau
local transactions = Transactions.create(players, { instances = { worlds, chests } })
local moved = transactions.transact({
    transactions.step(userId, takeFromBag, { item = itemId }), -- declared on players
    transactions.step(worldId, putOnGround, { item = itemId }), -- declared on worlds
})
```

One call, the same `Pending`, the same outcomes (`done`, `failed`, `unresolved`) and the same
reasons as on one instance. `instances` is an addition to `Config`; nothing else of the API
changes, and a game that passes nothing gets the module of 11.4, byte for byte in its keys.

### 36.2 One module over several hosts

- **The group** is the instance given to `create` (the first) and every instance of `instances`.
  It has one state, one coordinator, one counter of transaction ids and one decision store: the
  first instance's (`<storeName>.decisions`, `config.storeName`, or `config.decisions`).
- **The plug-in is registered on every host of the group**, one plug-in table per host, whose
  hooks know their host: the core runs decided steps only for the plug-in that reserves their
  slices, the very table that host registered (11.1).
- **A store belongs to one group at most**: the core refuses a plug-in name registered twice on a
  host, so a second `create` that names it raises.
- **Refused at creation**: an instance named twice, and two instances of `instances` with the same
  store name (their participants would bear the same names, 36.4).

### 36.3 Which instance a step goes to

A step names an operation and an id. **It goes to the instance that declares the operation**
(`host.declares`, a member of the host added for this). Operation names are unique in a game
(`OperationDefinition.name`), so that is one instance. When several instances of the group declare
the name (a game that declares one slice in two stores), only those that hold a session on the
id's record are kept, and exactly one must remain. None: `NotLoaded` when the operation is
declared but no instance that declares it holds the record, `Invalid` with the detail
`UnknownOperation` when no instance declares it. Several: `Invalid` with the detail `Ambiguous`.
This is the only refusal at `transact` that a group adds, and it is truly ambiguous: two
instances that both declare the operation and both hold the record.

No kind of record is assumed. A store of chests, of loot tables, or a guild bank keyed by user id
beside the players' store is routed the same way: two stores keyed by user ids both hold
`player/u1`, and the operation tells them apart. Routing by the kind of the record name
(`player/`, `world/`), as proposed, caps a group at two kinds and fails the first game with a
second store keyed by user id; routing by the instance that holds a session fails the same game.

### 36.4 The names of the participants

A participant is named, in the decision key and in the pending state each record stores, by its
record name (`player/u1`) when it belongs to the first instance, and by `<storeName>:<record>`
when it belongs to another (`Worlds:world/ww-1`). So:

- a trade on the first instance alone writes exactly what 11.4 writes, and a record a build before
  this one prepared reads the same: nothing existing changes;
- two records of the same name in two stores are two participants;
- the name tells a sweep which instance opens the record (36.7).

`:` is in no store name (`PART_PATTERN`) and in no record name. The first instance may share its
store name with one other instance (the inbox crosses two instances only then, 11.3): its names
carry no prefix, so they never meet another's.

### 36.5 The protocol does not change

Steps 0 to 5 of 11.4, each participant handled by its own host: the trial of step 0, the prepare
(a write 2 of that host's session), the check before the commit (`canMoveValue` of every
participant and `closing` of every host that holds one), the resolve, the report from what the
saved writes of the participants found. The decision is one key of the group's decision store.
For k participants: k prepares, one decision, k resolves, one removal, whatever the instances.
Crossing instances adds no write and no step to the protocol, so the model of
`spec/Transfer.tla` and every row of the failure table of 11.4 hold as they are.

### 36.6 A load on another server, the creator gone

A record that holds a pending transaction is resolved by the instance that loads it, on any
server, through the `resolveOnLoad` of the plug-in on that host: the abort first, then the
decision the key holds, then the acknowledgement under its own participant name, as in 11.4. The
plug-in of every instance reaches the group's decision store, because every server of the game
runs the same `create` call: the group, and so its decision store, is part of the game's code,
like its store names. Nothing waits for the first instance to hold anything, nor for the
coordinator's server to live.

**The one rule this adds: a group's decision store never changes while a record of the group may
hold a pending transaction**, as the store names never change (N3). It is checked where it can
be: a load whose own participant name is not among the participants of the pending state (an
instance moved into a group or out of one, another instance made the first) does not resolve it,
fails the load, counts `transactions.loadForeign` and warns. Resolving through a store other than
the one the transaction was decided in could abort one side of a committed trade. To change a
group, empty its decision store first (the sweep), or keep the old group until it is empty.

What is not checked: a new decision store for the same group, a game that changes
`config.storeName` or `config.decisions` and keeps its participant names. Its loads ask the new
store for the abort, find nothing, and abort what the old store says committed. The rule is on
the trades page with an example, beside the config it constrains, and in the comments of
`Config.decisions` and `Config.storeName` (review of 2026-12-04, F5); the spec of that example
shows the abort, so the page says what the code does.

No field naming the decision store is added to the stored pending state. Considered and left: a
build before this one carries a pending state through its merge by the fields it knows
(`readPrepared`), so it would drop such a field from the records of the first instance, and a
store the game gives (`config.decisions`) has no name to write.

### 36.7 The sweep

`sweepTransactionsAsync(ports, ids)` does not change. `ports.open(record)` is given the
participant names of the decision key, so a tool that sweeps a group opens a name with a prefix
on the instance of that store name, and a name without one on the first instance; the bench's
sweep ports do so (`sweepPortsOf`).

### 36.8 One instance closing, the other still holding a participant

Every instance binds its own close (7.7). An instance that begins to close while a trade in
flight has a participant on it:

- before the decision, the check before the commit sees its host `closing`, and the coordinator
  asks for the abort;
- after the decision, its participant's release waits for the reservation (7.2) and carries the
  outcome, as on one instance, while the participants of the other instances are resolved by
  their own writes.

The `beforeClose` of every host waits for the transactions in flight of the whole group, within
the few seconds the core gives it. A trade cut by a shutdown is never applied on one side alone.

### 36.9 Budget and cost

The instances of one server share one write window and one throttle pause (`serverShareOf`, E3),
and the writes of the decision store count against it. A trade of k participants makes 2k record
writes and two calls to the decision store (the decision, the removal), plus one acknowledgement
for each participant resolved by another server. Each record write is a full save that renews the
lease and moves the next periodic save of its session a period later, so over a minute a trade
adds less than two writes per participant ([`transactions.md`](transactions.md), "What a trade
costs", gives the measure). **The cost does not depend on the number of steps**: forty items moved
in one `transact` cost what one item costs. One more participant costs two record writes, which
is why `maxParticipants` keeps its default of 4.

### 36.10 Ids

Session ids and transaction ids are counted on the write window that every instance of a server
shares (`ServiceTypes.WriteWindow`, `serverShareOf`), never per instance: a session id is
`"<jobId>#<n>"` (`buildSessionId`) and a transaction id `"<jobId>.<n>"` (`startTransaction`). So the
holds of the group, kept by session id, never mix two instances, and two groups of one server that
write to the same decision store never give two transactions one id (11.4, review m145, point 2).
Both are unique only as long as job ids are; a decision is adopted only by the participants it
names, so services that repeat a job id cannot make one transaction take another's outcome (11.4,
"A decision this build cannot read").

### 36.11 What does not cross: the inbox between two store names

The inbox still crosses two instances only when they share the store name (11.3). It is not
changed here because it is not a small step. An entry is written into the target's key, which the
sender locates with its own naming; and the sender's `sent` and the target's `applied` are kept by
the record name of the partner, so two stores keyed by user id would share their counters: an
entry from one would be taken for a replay of the other, and refused or parked. Fixing it means
naming the partners with their store in the stored inbox (a change of its stored form) and
routing the target to the instance that declares its credit. On one server the transaction now
makes every move the inbox crossing made; between servers a game keeps one store name for the two
instances, or sends through the instance that names both sides.

### 36.12 Proof

Specs next to the files: routing over three and four instances, the refusals, the participant
names, a member that resolves at its load with the first instance gone, the refusal of a pending
state from another group, a trade with forty steps that costs the writes of one. Bench: the
scenarios `worldChestSplit`, `groundDropSplit` and `worldCreationSplit` with their moves as
trades across two instances, `chestFrenzy`, `deathDrop`, and `storeSpan` over three and four
stores, forty seeds each, checked over every record of every store
([`transactions.md`](transactions.md), "Results across instances").

## 37. A purchase that acts on a world

Owner's decision of 2026-12-03 (candidate A, the voucher, responsibilities kept apart): a
developer product bought by a player that upgrades a world, or gives an effect to every player
of a world, a record of another store. Requirements T5, T2, T4.

### 37.1 The two steps

- **The grant credits a voucher in the buyer's record**, and nothing else: an operation of the
  players' store, keyed by the purchase id, bound with `receipts.handle`. One store, one write
  that carries the voucher and the purchase id, `PurchaseGranted` after that write: the receipt
  keeps exactly the guarantee of 11.2, and the refusal of a change to another instance inside a
  grant (review m145, point 3) stays as it is.
- **A trade spends the voucher on the world** (design 36): the step `spend` on the buyer removes
  the voucher, the step on the world applies the effect, both or neither. It runs when the server
  holds both records, and is the game's call: when the buyer joins, when the world loads, after a
  receipt answers `PurchaseGranted`, and again after a trade that settled `failed`. Every voucher
  of the buyer for that world goes in one trade: a record takes one trade at a time, and the cost
  does not depend on the number of steps (36.9).
- **Until then the voucher waits in the buyer's record**, saved, wherever the buyer goes.

The receipt names no world, so the world is saved in the buyer's record before the prompt opens
(`aim`, a field of the vouchers slice, confirmed by `saveAsync`), as the receiver of a gift is
(32.6); the grant reads it from there.

### 37.2 What the library adds: nothing

No change to the receipts module, to the transactions module, or to the API. The grant is one
operation on the buyer (11.2), the spend is one trade across two instances (36), and the voucher
is a slice of the game. Considered and left:

- **A grant that runs a trade.** The trade would leave in writes of its own, after the answer or
  before it: a crash between the receipt's write and the trade's loses the purchase or grants it
  twice, which is what the refusal of 11.2 is there for.
- **A helper `receipts.handleWorld(product, worldOf, operation)`.** It would package the voucher
  slice, the spend and the redeem calls, but the slice is the game's (its shape, its migrations,
  what the game shows of it), and when to redeem is the game's (the joins, the loads, a timer).
  Twenty lines of game code, shown on the receipts page and run by its spec, cost less than an
  API that must hold for every game after 1.0.

### 37.3 Why not the inbox

The voucher waits in the buyer's record instead of travelling to the world record by the inbox.
The inbox crosses two instances only when they share the store name (36.11): the two-store setup
keeps worlds under a name of their own, and changing the inbox's stored form is not a small step.
A game that keeps players and worlds under one store name can send the effect from the grant
through the inbox, as a gift whose receiver is the world record (32.6): it then reaches the world
wherever it loads, even if the buyer never comes back. With two store names, a voucher whose buyer
never returns to a server of the world stays in the buyer's record, where the game can show it.

### 37.4 Every case

- **The world held by this server**: the grant's write, then the trade, about a second later.
- **The world held by no server or by another** (bought from a lobby): the voucher waits; it is
  spent on the first server that holds the buyer and the world together.
- **The buyer leaves or the server crashes at any step**: before the grant's write, nothing was
  saved or answered, and Roblox presents the receipt again; after it, the voucher is saved; during
  the trade, the next load of either record finishes it or undoes it (11.4), so the voucher is
  gone exactly when the world holds the effect.
- **The same receipt again** (after a crash, on another server): its purchase id is in the buyer's
  record, so `PurchaseGranted` and no second voucher.
- **The world's server shuts down mid-way**: no trade commits while the store of a participant is
  closing (36.8); one decided is finished by the next load of each record.
- **A purchase while a voucher is being spent**: the trade reserves the buyer's vouchers for about
  a second (11.4), the grant is refused and answers `NotProcessedYet`, Roblox presents it again.

### 37.5 Proof

The example of the receipts page with its spec (`bench/examples/docs/modules/worldPurchase`): the
voucher saved with the receipt and the world untouched, then spent once; bought from a lobby,
the vouchers waiting and spent on the server of the world in one trade, the receipt presented
again there; a second purchase during a spend granted once. The bench scenario `worldPurchase`
(`bench/transactions/stories/worldPurchase.luau`, checked by `checkPurchases`), forty seeds: a
lobby, the server of the worlds and the one that takes them over; crashes at any write of the
lobby or of the server of the worlds, Unknown answers in the stores of players, worlds and
decisions, players going between the lobby and the worlds (right after a purchase too), receipts
presented again on whatever server the buyer is on, granted ones too, and a shutdown of the
server of the worlds. Each purchase acts on its world exactly once, never zero once Roblox was
told `PurchaseGranted`, never twice ([`transactions.md`](transactions.md), "Results of a purchase
that acts on a world").

## 38. A smaller zone `tx` (proposal of 2026-12-09)

Proposal for the owner's review, before any code. The rule of the owner (2026-12-02): every field
a record stores needs a real case, since a stored field is kept for the life of every game. No game
has real players yet: this is the last moment a field leaves at no cost. Only the zone `tx` of the
transactions module changes; the protocol, the decision key, the public API and the guarantees of
T2 and T6 stay as they are.

### 38.1 What the zone stores today

Measured on the memory world (two players, four trades; sizes in JSON with a real job id, 36
characters):

```json
"tx": {
  "count": 4,
  "resolved": {
    "<jobId>.1": { "n": 1, "outcome": "applied" },
    "<jobId>.2": { "n": 2, "outcome": "aborted" }
  },
  "pending": { "id": "<jobId>.5", "participants": [...], "steps": [...], "slices": [...],
               "by": "<jobId>", "at": 1800000000 }
}
```

One entry of `resolved` takes about 71 bytes; with `outcomesKept` at 20, about 1.4 KB of every
record that traded, written again at each of its saves.

### 38.2 Each field and its case

| Field | Real case | Verdict |
|---|---|---|
| `resolved` ids | A late prepare for a trade the record resolved is refused (11.4); an `unresolved` report settles from it (A6) | kept |
| `resolved[id].outcome` | The report tells `applied` from `aborted` | kept as the sign of `n` |
| `resolved[id].n` | Which outcome is dropped first; `PastTrade.n` of `listAsync` | kept, as the value itself |
| `count` | `TradesView.count`; the `n` of the next outcome | **removed**: it is the highest `n` kept, since the most recent outcome is always kept (`outcomesKept` is at least 1). `readZone` already takes the highest of the two |
| `pending.id`, `participants`, `steps`, `slices` | The protocol: resolve at the next load, refuse a pending state of another group (`loadForeign`), reserve the slices | kept |
| `pending.at` | Support sees since when a trade is stuck (`Prepared.at`) | kept |
| `pending.by` | The server that started the trade (`Prepared.by`) | **removed**: the id is `"<jobId>.<n>"` and `by` is that job id (`startTransaction`); it is read back from the id |

The decision key keeps all its fields. Its `by` is **not** the job id of the trade's id: the abort
of a trade whose server is gone is written by a load on another server (36.6), and `by` names that
one. The key is removed once every participant acknowledged it, so it costs nothing in records.

### 38.3 The new form

```json
"tx": {
  "resolved": { "<jobId>.1": 1, "<jobId>.2": -2 },
  "pending": { "id": "<jobId>.5", "participants": [...], "steps": [...], "slices": [...],
               "at": 1800000000 }
}
```

- `resolved[id]` is a whole number: `n` for an applied trade, `-n` for an aborted one, `n` from 1.
  About 45 bytes an entry instead of 71: about 0.9 KB for 20 outcomes instead of 1.4 KB.
- `count` is not stored. Read, it is the highest `|n|`, 0 when `resolved` is empty.
- `pending.by` is not stored. Read, `Prepared.by` is the id up to its last `.`, the empty string
  for an id with no `.`.
- Only the stored form changes: `Memory`, `Recorded`, `Prepared`, `PastTrade` and `TradesView`
  keep their shape, and the conversion happens in `readZone`, `readPrepared` and the function
  that writes the zone. `bench/api/kura.api.txt` does not move.

### 38.4 Records written before

**Owner's decision of 2026-12-09: (b).** No game has real players, so the six lines of (a) would
be kept for ever for records that only test stores hold. A35 says a 1.x never stops reading a
record an earlier 1.x wrote, so this change is released as a major version. The two ways weighed:

- **(a) Read both forms.** `readZone` takes an entry of `resolved` that is a number
  or the old table `{ n, outcome }`, and a stored `count`; `readPrepared` ignores a stored `by`.
  The next write stores the new form. About six lines in two functions, covered by a spec of each
  old field. Version 1.3.0, and nothing to wipe.
- **(b) Read the new form only (chosen)**, as format 1 was refused in 30.9. An old entry is skipped as an
  unreadable outcome is today: a record that traded under 1.2 forgets its outcomes, so a late
  prepare of those trades is no longer refused. Nothing fails to load: an old pending state still
  reads (its `by` is ignored), and an old entry is dropped at the next write. A test store that
  may hold a trade in flight is wiped. It breaks A35, so the version is 2.0.0.

A build of 1.2 or older that reads the new form (a rollback) skips its outcomes and numbers from
the top again. A35 promises no downgrade; with no game in production it is noted in the
CHANGELOG only.

### 38.5 The golden records cover the modules

The golden cases (A35) play the core alone: no golden record holds a zone of a module, so CI
would not see a change of `tx`, `receipts`, `sent`, `applied` or `ordersDone`. A new case,
`modules`, plays a record that traded, bought a product, sent and received a transfer and was
given an order, and checks what a load reads of it (`listAsync`, the receipts it keeps, the
partners it remembers). From 1.3.0 on, each release keeps it like the others.

### 38.6 Build and proof

One branch: the conversion at the boundary, `TransactionFormat` (its estimate of the bytes of an
outcome corrected), the example of `docs/modules/trades.md` (the stored zone), the golden case,
the specs. Specs: `readZone.spec` (new form, old form, a mix of both, a value that is neither,
`count` and `by` read back), `mergeTransaction.spec` and `listTrades.spec` unchanged in what they
expect of the API. Fast loop: unit specs, both solvers, lints. In the background, before the first
game goes to production: the 40-seed sweeps of the trade scenarios and the real suite. The TLA+
models see an outcome as applied or aborted, never its stored form: they do not change.
