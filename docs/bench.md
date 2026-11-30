# The fault-injection bench

A deterministic simulation, in Lune, of a Roblox experience: several game servers, the data
stores, MessagingService, players and purchases, in virtual time. A player-data library runs in it
unmodified, a small test game moves value on top of it, failures are injected, and invariants are
checked on the whole recorded history. The same seed gives the same history, byte for byte.

The bench comes before the library: a guarantee of `docs/requirements.md` is kept when its scenario
and its invariants pass here, not when the code compiles. It is first run against ProfileStore, as
a baseline: see `docs/bench-baseline.md`.

A simulated bench only tests its simulations. What it cannot tell is listed under
[Known limits](#known-limits). The core also runs on real servers, on a few scenarios: see
[The core on real servers](#the-core-on-real-servers).

## Running it

Install the toolchain with `rokit install` (Lune 0.10.4), then, from the repository root:

```
lune run spec                                   every spec under bench/ and src/
lune run spec -- fakes                          the specs whose path contains "fakes"
lune run bench -- list                          the scenarios
lune run bench -- replay frozenServer 4         one scenario, one seed
lune run bench -- sweep --seeds 40              seeds 1 to 40 of every scenario
lune run bench -- sweep --seeds 40 --scenario soup --adapter naive
lune run conformance -- simulate                the conformance report, from the simulated engine
lune run conformance                            the conformance suite on the real service (needs a key)
lune run realcore -- simulate                   the core on real servers, from simulated servers
lune run realcore                               the core on real Roblox servers (needs a key)
```

- `replay` prints every violation and the measures of the run, and writes the whole history to
  `bench-out/<adapter>-<scenario>-<seed>.history.txt`, one event a line. A seed that fails in a
  sweep fails the same way when replayed.
- `sweep` prints, per scenario, the violations by requirement id, the longest and median stale
  window, the data lost and the seeds to replay, and writes the same to
  `bench-out/sweep-<adapter>.md`. It exits with 1 when a guarantee was breached.
- Adapters: `profilestore` (the default), `profilestore-60` (the same with an auto-save every
  60 seconds), `naive` and `naive-transact` (the deliberately broken module, see below).
- `bench-out/` is ignored by git.

Type analysis and formatting, as the specs do not run them:

```
luau-lsp analyze --platform=standard --ignore "bench/reference/**" bench .lune
stylua --check bench .lune
```

`.luaurc` sets strict mode for the whole repository and maps `@lune` to the definitions
`lune setup` installs in the home directory. The bench passes the strict analysis of luau-lsp
1.69.0 with no error. The one file that is not analysed is the third-party library
(`bench/reference/profilestore/ProfileStore.luau`): it is kept byte for byte, starts with
`--!nocheck`, and is left out of formatting too. The two scripts of the Luau execution tasks,
`bench/cloud/task/main.luau` and `realcore.luau`, are `--!nocheck` as well: they are the files that
name Roblox globals, which the standard platform does not know.

## Reuse of KeepBlox's bench: decided against, ideas credited

KeepBlox (https://github.com/XopoIII/KeepBlox, MIT, read at commit `45cc6b8`) ships the closest
thing to this bench: a virtual-time simulator with fake DataStore, MemoryStore and
MessagingService, a ledger of invariants, and ProfileStore run unmodified in it. The requirements
planned to start from it. After reading it, we wrote our own instead, for these reasons:

1. **It does not run on plain Lune.** It targets LuneBlox, its author's fork of Lune. Its sources
   use `const` declarations and `read` property modifiers throughout, in the library and in the
   tests, and Lune 0.10.4 rejects a `const` declaration as a syntax error (checked with a one-line
   script of our own). Reusing it meant rewriting every file anyway, or adopting a runtime we do
   not control.
2. **Its scheduler cannot freeze a server.** It can drop the threads of a server (a crash) but not
   suspend them and resume them in any order, which is the failure this project is about. That
   is the core of a scheduler, not an addition to it.
3. **Its model of value has no transfers.** A player's data is a counter of steps per session, and
   the ledger checks three things: an acknowledged save lost, a write by a server that does not hold
   the lock, a session counter going back. There is no conservation across two keys, no value
   leaving through a stale session, no receipts. Our invariants need a game that moves value.
4. **Our conventions differ.** One function per file, types and constants in their own files,
   strict Luau with no unexplained cast: its modules are multi-function tables with `any` at most
   boundaries.
5. **We do not run third-party code.** Its code and tooling were only read. Porting code that we
   could never run in its own environment would have meant trusting it unseen.

No code was copied. These ideas were taken from it, with thanks:

- one coroutine scheduler in virtual time, threads grouped by server, the earliest wake first and
  a seeded draw among threads due at the same instant;
- every service call being a yield point, so every call is a place where another server can act;
- loading the unmodified library once per simulated server into its own globals, so module state
  is per server;
- an adapter that translates one library's API and adds no behaviour, and a naive adapter whose
  only job is to prove that the checker catches what it claims to;
- several story lines (a departure the old server has not noticed, a server cut off from
  messaging, shutdown with fifty players on a slow data store, an outage, a random soup);
- facts its author measured on the real service and wrote down next to the fakes: a transform that
  throws or yields cancels the write without an error and is not run again; a request over the
  experience budget fails rather than queues; the per-server request rate. Our own run on the real
  service has since confirmed the part about a transform that throws, and refined the last (see the
  open questions).

## The model

Everything below is in `bench/sim` (the core) and `bench/fakes` (the Roblox services).

**Time and threads.** There is one scheduler. Every simulated thread is a coroutine that belongs
to an owner: a server, the Roblox services, or the scenario director. A thread yields by sleeping;
the scheduler wakes the earliest sleeper and jumps the clock to it. Among sleepers due at the same
instant, a draw from the seed picks. Nothing reads the host's clock and nothing waits for real.
A sleep is a plain `coroutine.yield`, so a thread that library code resumed itself with
`coroutine.resume` and that then waits hands control back to its resumer, as in the engine.

**Randomness.** One seed, split into independent streams (scheduler, latency, faults, game,
scenario, ids, messaging), so drawing one more number in a scenario does not shift the order of
the threads.

**Servers.** A server has a JobId, its own clocks, its own request budget, its handles on the data
stores and on MessagingService, and its own copy of the library, loaded into its own globals:
`game`, `game:GetService`, `task` (`spawn`, `defer`, `delay`, `wait`, `cancel`), `os.time` and
`os.clock`, `RunService.Heartbeat`, `HttpService` (GUIDs from the seed, JSON), `BindToClose`,
`Instance.new("DataStoreOptions")`, `warn` and `print`. A frame is 1/30 s. A server can:

- **crash**: all its threads are dropped where they stand; a request that had already left still
  reaches the service;
- **freeze and resume**: all its threads stop; when it resumes, the overdue ones become due at
  once, in an order the seed decides; its clocks kept running meanwhile, and the answers to the
  requests it had sent are waiting for it;
- **lose the data stores** but keep its players, or lose MessagingService;
- **shut down**: its BindToClose callbacks run concurrently, and the server is killed when they
  have all returned or after 30 seconds.

**Clocks.** `os.clock` and `os.time` of a server run at the server's own rate (drift), and
`os.time` carries an offset. The service has its own clock, exact, which stamps `UpdatedTime`.
Second 0 of a run is a UTC hour boundary.

**Data stores.** Behind the port of `bench/fakes/DataStoreTypes.luau`, which mirrors
`GlobalDataStore`: `GetAsync`, `SetAsync`, `UpdateAsync`, `RemoveAsync`, key info with `Version`,
`CreatedTime`, `UpdatedTime`.

- **Cache.** A value a server read or wrote is served to it again for a few seconds without a
  request, in no time and at no cost, and it can be stale: another server may have written the key
  since. `GetAsync` and the first run of an `UpdateAsync` transform both read it, as measured on
  the real service. Each cached value draws its lifetime from the seed between 0 and 4 seconds, so
  a sweep meets the stale read and the fresh one; a scenario changes the range through
  `world.cache.lifetime`, and a maximum of 0 turns the cache off.
- `UpdateAsync` runs the transform on the cached value when there is one, on a read of the service
  otherwise, then sends a write that only commits if the key was not written since that value was
  read; otherwise the transform is run again on the service's value. Returning nil cancels. A
  transform that throws or yields cancels without an error. The user ids and the metadata of the
  key are replaced by what the transform returns, and cleared when it returns none. That the
  commit stays conditional after a stale cached read was measured on the real service: Q8.
- A value is copied when the call is made and again when it is read. What a real data store refuses
  or silently changes is refused: a number that is not finite, a function, a table with mixed keys
  or holes, a table that contains itself, a key name over 50 characters, a value over 4 MB.
- `Version` changes at every write. The versions a key lists are one per UTC hour: the last value
  written in each hour that saw a write.
- Budgets: per experience and per minute, reads 300 + 40 x players and writes 300 + 20 x players;
  a request over it fails. Per server, one budget per request type (`GetAsync`,
  `SetIncrementAsync`, `UpdateAsync`), each refilled at 60 + 40 x its players per minute, starting
  with two minutes of that rate (120 for a server with no player, measured) and holding three at
  most (a guess: 146 was seen); a request over it waits in a queue of 30, and the next one fails at
  once. A request draws when it is sent: a read from the cache draws nothing, `SetAsync` and
  `RemoveAsync` draw 1 `SetIncrementAsync`, and an `UpdateAsync` draws 1 `UpdateAsync` and
  1 `SetIncrementAsync` once, when its first write is sent, so nothing when it cancels and nothing
  more when its transform is run again.
- The documented 4 MB of writes a minute per key is kept as a figure (`keyBytesPerMinute`) and
  **not enforced**: unconfirmed, see Q3.
- Latency: a round trip of 0.05 to 0.3 s by default, drawn per call, changed by a scenario (1 to
  3 s for the slow data store). The request travels on a service thread and the answer on a thread
  of the server, so a frozen server's write still lands and its answer waits.
- Faults (`bench/fakes/createFaults.luau`): a rule hits the calls that match its operation,
  server, store and key, with a probability and a count. `error` fails the call before anything is
  written, `committedError` lets the write land and then fails the call, `delay` holds it.
  `failNext(op, key, "before" | "after")` is the short form a game test can use (requirement A8).
  Every hit is recorded in the history.

**MessagingService.** At most once, no order: each delivery is lost with a probability the
scenario sets, when either end is cut off, and, by default, when the subscriber is frozen at that
moment. Whether the real service still delivers to a server that resumes is not known, so one
scenario runs both ways.

**Players and the platform.** `bench/game/createPlatform.luau` knows where each real player is. It
tells a server when a player joins or leaves, or does not tell it: an *unnoticed* departure leaves
the old server serving the player until it is told (a lagging server, a server resuming from a
freeze). It also calls `ProcessReceipt` for every purchase until a server answers
`PurchaseGranted`, again at each join, and can miss an answer and ask again.

**The history.** Every committed write (with the value), every load, save result, release,
session end, game action, injected fault, crash, freeze and shutdown is recorded with the true
time. The invariants read nothing else.

## The adapter interface

`bench/adapters/AdapterTypes.luau`. An adapter translates one library and adds no behaviour:

| Member | What it is |
|---|---|
| `boot(server)` | Starts the library on one simulated server and returns the functions below |
| `load(userId, hooks)` | Loads a profile and takes the session; nil when it failed or the player left |
| `session.data` | The live data, read and changed in memory |
| `session.isActive()` | Whether the library still considers the session its own |
| `session.save()` | Saves now and answers `Saved`, `NotOwned`, `Failed` or `Unknown` |
| `session.release()` | Saves and releases; same answers |
| `hooks.onSave` | Every save the library finished, with what it says it stored |
| `hooks.onSessionLost` | The session ended without the game asking |
| `processReceipt(session, id, grant)` | Grants a purchase the way the library documents, and answers the platform |
| `transact(changes)` | Optional: changes to several profiles as one, all or nothing |
| `readStored(value)` | For the checker: the player data, the lock holder, the session counter and the `lastSession` of a stored value |

Adapters today:

- `createProfileStoreAdapter`: ProfileStore 1.0.3 as patched by Scribe
  (`bench/reference/profilestore`, see `THIRD-PARTY.md`), used as its documentation says, with
  `SaveAwait` for receipts. It has no transaction.
- `createNaiveAdapter`: `GetAsync`, `SetAsync` every 30 seconds, no lock, the template when a read
  fails. With `naive-transact` its two-write "transaction" is offered as a transaction.

- `createPlayerDataAdapter` (`--adapter playerdata`): the core of this repository, session mode,
  through its public API. The test game still changes `session.data` in place, so the adapter
  hands that table to each save through the library's `beforeSave` hook, and `isActive` is the
  library's `exitsOpen`. It has no transaction and no transfer yet, so the gifts and the chest
  deposits of the test game are still two changes made by hand. The read without the cache that
  the core polls with is emulated in `createBenchServices`, by reading again until the answer
  took time, until the fake has one.

That third adapter is the place where the interface grows named operations.

**Pending that adapter**, the receipt scenarios (`receiptReplay`, `receiptGrantImpossible`,
`shutdownDuringPurchase`) run against the two adapters above only: `processReceipt` of the third
one will be `receipts.process` of `src/modules/receipts`. Until then the module is held to the
same two rules, T5 and E2, by seeded stories in its specs (`runReceiptStory`): two servers over
one store, answers the platform misses, saves that fail or land and raise, changes of server
with and without a last save, and shutdowns. They prove the module against a stand-in for the
core, not the core.

## The test game

`bench/game`. On each server, a player with a live session acts every one to three seconds:

- **earn** coins, and sometimes mint a unique item (ids are never reused);
- **gift** coins to another player of the same server;
- **drop** an item on the ground of the server (memory only), **pick up** the oldest one;
- **deposit** an item or coins into a world chest, a key no player owns, written by the game with
  `UpdateAsync` after the profile was debited in memory;
- **buy** a product, which the platform turns into `ProcessReceipt` calls.

It is written as a careful game on top of a profile library would be: state keyed by user id and
never by the Player object, one visit per player at a time, `isActive()` checked before value
leaves a profile, the player sent away when the session is lost. A transfer between two profiles
is two changes in memory unless the library has a transaction, because that is all a game can do
by hand. Transfers are kept by id on both sides, so the checker can find, or not, each side in the
stored data.

## The invariants

`bench/invariants`, all checked on the recorded history after the run.

| Id | Invariant | How it is checked |
|---|---|---|
| P1 | Only the holder writes owned data | Every write that changes a profile's data comes from the server holding the record in the version it replaced (or loading a record nobody holds). The session counter of a key never goes down. A lock is never taken outside a load |
| P2 | No value leaves through a server that no longer holds the record | Every gift, drop or deposit happens while the acting server is the holder. Measure: the **stale-serving window**, the seconds a superseded session stays served, frozen time not counted |
| P4 | A player gets a session or a refusal | Every arrival ends in a load, a failed load or a kick. Measures: load time, failed loads |
| T1, T2, T4 | Value is conserved across transfers | At rest, a credit is durable only with its debit: gifts (T1, or T2 when they went through a transaction), chest deposits (T4). A debit durable without its credit is counted as value destroyed, and breaches T2 only |
| I1 | A unique item is in one place | At rest, no item id is in two containers. Items in none are counted as lost |
| E1 | Saved means on the key | Every save reported `Saved` matches a write of exactly that data by that server. Measures: writes that landed while the call raised, whether the library later recognised them (it needs `lastSession` in the record), releases that landed but were not reported saved |
| E2, T5 | Nothing granted twice, no purchase lost | Every receipt answered `PurchaseGranted` is in the stored profile, once |
| E4 | Closing saves everything it can | BindToClose never returns while a release is in flight. Measures: shutdown time, servers killed at 30 s |
| E5 | A failed load destroys nothing | A session that loaded less than the key held never writes the key |
| - | Data lost | Progress the real player saw and that the next load, or the final state, does not have, in actions and in seconds of play |
| CHECK | The run itself | No thread threw; every stored profile adds up from its own records |

The ground truth for "who holds the record" is the lock in the key when the library keeps one
there, and otherwise the last server that loaded the profile.

`bench/invariants/checkHistory.spec.luau` proves that the checks bite: the naive adapter is caught
on P1, P2, T1, I1, E4, E5, T5, and on T2 with its two-write transaction.

## The scenarios

`bench/scenarios/stories`, one file each. Every scenario takes a seed, which sets its timings as
well as the interleaving. After the script, every run is brought to rest the same way: frozen
servers never come back, running servers shut down, and the final state is judged.

| Scenario | For | Story |
|---|---|---|
| `changeOfServer` | P4 | Players hop between three servers, arriving up to five seconds after leaving |
| `rapidRejoinSameServer` | P4 | Leave and rejoin the same server within two seconds, five times |
| `rejoinOldPlayerReferenced` | P4 | Rejoin before the server handled the departure of the previous Player object |
| `releaseWrittenButErrored` | P4, E1 | The release write lands but the call raises; the player joins another server at once |
| `serverCrash` | E3, P4 | A server crashes mid-play; its players come back elsewhere |
| `frozenServer` | P1, P2, P3 | A server freezes, players move on, it resumes; messages sent to it meanwhile are lost |
| `frozenServerBuffered` | P1, P2, P3 | The same, with messages delivered when it resumes |
| `unnoticedDeparture` | P2, P4 | The old server has not noticed the departure; messaging works (the control) |
| `lostReleaseMessage` | P2, P3, P4 | The same with every message lost |
| `clockSkew` | P3 | The same with working messages, wall clocks off by up to ten minutes, rates by 1 percent |
| `stolenReleasedThenOldWrites` | P1 | Taken from a holder that does not know it, released by the taker, then written by the old holder |
| `massDepartures` | E3, P3 | 26 of 30 players leave within seconds; the 4 who stay must still be saved on time |
| `repeatedSaveFailures` | E1, E2, E3 | Most writes of one server fail for fifteen minutes, some after landing |
| `serverLosesDataStore` | P2, P5 | One server loses the data stores and keeps its players |
| `dataStoreOutage5Min`, `dataStoreOutage1Hour` | P5, E5 | Every call fails for the whole experience |
| `shutdownFiftyPlayers` | E4 | Shutdown with 50 players, calls taking 1 to 3 s, eight releases already in flight |
| `giftThenCrash` | T1 | A gives to B, B leaves and is saved, the server crashes before A is saved |
| `receiptReplay` | E2, T5 | Purchases with lost answers, writes that raise after landing, replays on another server |
| `receiptGrantImpossible` | T5 | A purchase on a server whose saves cannot land, which then crashes |
| `shutdownDuringPurchase` | E2, E4, T5 | Six purchases with calls taking up to 3 s, a shutdown within two seconds, receipts replayed on another server |
| `transactionInterleaved` | T2 | A gift through the library's transaction, with a crash, a concurrent writer or a contender injected at the step the seed picks. Not applicable to a library without transactions |
| `soup` | several | Twenty minutes of everything on three servers and ten players |

The transfers module and the dropped items have scenarios of their own, with their own checks and
their own command (`lune run transfers`): see [`transfers.md`](transfers.md). They run on a
stand-in host (`bench/standin`) until the core can host a plug-in.

## The data store conformance suite

The fake data store is only worth what it shares with the real one. `bench/conformance` states that
shared behaviour as cases that can run against either:

- a case is a plain function `(harness, expect)` in `bench/conformance/cases`, listed in
  `conformanceCases.luau`; it uses no Lune and no Roblox API;
- the harness (`ConformanceTypes.Harness`) gives it store handles behind the port, unique keys,
  `spawn`, `wait`, the service time and the versions of a key;
- what only a fake can do is an optional capability the case declares in `needs`: `faults`
  (`failNext`) and `limits` (limits small enough to reach).

In Lune, `conformanceCases.spec.luau` runs every case on the fake. On a real Roblox server, a
runner loops over the same list with a harness built on `DataStoreService`, `task` and
`ListVersionsAsync`, and skips the cases whose `needs` it cannot provide: see
[Running the conformance suite on the real service](#running-the-conformance-suite-on-the-real-service).

| Case | On the real service |
|---|---|
| `setThenGet` | yes |
| `updateTransformsValue` | yes |
| `updateNilCancels` | yes |
| `updateRerunsOnConflict` | yes |
| `removeReturnsOldValue` | yes |
| `transformErrorDoesNotWrite` | yes |
| `refusesUnstorableValues` | yes (the real service refuses some values and changes others; the case accepts both) |
| `updatedTimeIsServiceClock` | yes, within the tolerance of the server's own clock |
| `updateClearsUserIdsAndMetadata` | yes |
| `hourlyVersions` | could, but not by this route: it waits for the next UTC hour and a task lasts 300 seconds. The `versionPerWrite` measurement covers what fits |
| `committedWriteThenError` | no: needs `faults` |
| `errorBeforeWrite` | no: needs `faults` |
| `experienceBudgetThrottles` | no: needs `limits`; on a live experience it would burn the budget every server shares |
| `serverQueueOverflows` | no: needs `limits`, for the same reason |

The questions the fakes disagreed on and the documentation does not settle, with what the first
run on the real service answered (one run, one server with no player, 44 seconds). The fake now
follows every answer below; a figure read from the request budgets is approximate, since they
refill while a call runs and the engine does not report them at every instant.

1. **Q1.** Whether an `UpdateAsync` whose transform is run again draws on the budgets again.
   **Run 1: no.** A call whose transform ran twice (`rerunCost`) cost no more than one that ran it
   once.
2. **Q2.** Whether a request over the experience budget fails or waits (here: fails at once).
   **Still open.** Not measured: passing the budget takes more than 300 requests in a minute, which
   the run does not send.
3. **Q3.** Whether a write over the per-key throughput fails or waits. **Still open, and the limit
   itself is unconfirmed**: three writes of 1.6 MB to one key within a few seconds (4.8 MB, over
   the documented 4 MB a minute) were all accepted, each in about 0.3 s (`keyThroughput`). The
   fake no longer enforces the limit until a run finds where it bites.
4. **Q4.** Whether a cancelled `UpdateAsync` still costs a write. **Run 1: no, it costs nothing**
   (`callCosts`): a transform that returns nil or throws on a cached value sends no request at all
   (0 s, no budget). A committed `UpdateAsync` drew 1 from the `UpdateAsync` budget and 1 from
   `SetIncrementAsync`, and nothing from `GetAsync`. A transform that throws does not make
   `UpdateAsync` raise.
5. **Q5.** The per-server rates and the size of the start-up burst. **Run 1, for a server with no
   player**: every request type starts at 120 (`startupBudgets`) and refills by 6 in 6 idle
   seconds, 60 a minute (`budgetRefill`). A budget was seen at 146, so it holds more than its
   start; how much is not known. **Still open**: the rates with players and under load.
6. **Q6.** Whether `Version` changes at every write or only with the hourly version. **Run 1: at
   every write**, while `ListVersionsAsync` listed one version after three writes in one hour
   (`versionPerWrite`). **Still open**: the hourly half, which needs a run within 75 seconds of a
   UTC hour.
7. **Q7.** Whether MessagingService delivers to a server that resumes after a freeze. **Still
   open.** Not measured: a Luau execution task cannot freeze the server it runs on.
8. **Q8.** Run 1 showed that `GetAsync` **and the transform of `UpdateAsync`** are given a value
   cached on the server while the key holds a newer one (`updateReadsCache`: the transform saw 4,
   the key held 5). That transform returned nil, so the run did not say what a commit does then.
   Does `UpdateAsync` run the transform again on the current value before it commits, or can it
   commit a result computed from the stale value over the newer one? **Answered by run 2: the
   commit is conditional.** `staleCacheCommit` was `atomic` in 3 of 3 rounds: the transform first
   saw the cached count, was run again on the current one, and that result was committed (it saw
   12 then 14, 18 then 21, 25 then 28). The fake is right as it stands. The measurement stays in
   the suite, so a change of the service would show as a `stale` round.

Also learned from run 1: a transform that returns the value alone clears the user ids and the
metadata of the key (now the case `updateClearsUserIdsAndMetadata`); the errors a refused value
raises are `tables cannot be cyclic` and `104: Cannot store Dictionary in data store. Data stores
can only accept valid UTF-8 characters.`

## Running the conformance suite on the real service

`lune run conformance` takes the suite to a real Roblox server and brings back, per case, whether
it passes there and whether the fake agrees. It is the only part of this repository that talks to
Roblox, and it only does so with a key given in the environment.

### How it works

1. `rojo build conformance.project.json` builds a small place: `bench/conformance`, `bench/fakes`
   and `bench/spec` under `ServerStorage.bench`, specs left out. The cases are the files the Lune
   spec runs, unchanged; their relative requires resolve in the place as they do on disk.
2. The place is saved as a new version of a private test place (Open Cloud place publishing, with
   `versionType=Saved`: nothing is published).
3. An Open Cloud Luau execution task runs `bench/cloud/task/main.luau` on that version. That script
   is the one file that names Roblox APIs: it builds the engine of
   `bench/conformance/real/RealTypes.luau` from `DataStoreService`, `task`, `DateTime` and
   `HttpService`, and hands it to `runOnServer`, which is plain Luau like the rest of the bench.
4. `runOnServer` runs each case that needs neither `faults` nor `limits` and is not `slow`, behind
   the same port, on the real `DataStoreService`, and makes the measurements below. Every result is
   one line of JSON behind the prefix `CONFORMANCE-RECORD`, printed and also returned.
5. The runner polls the task, reads its logs, and runs the same cases on the fake in Lune. A case
   that passes on both sides is `pass`; one that passes on one side only is a `divergence` (the fake
   does not model the service there); `fail` is both; `skipped` and `missing` say why.
6. The stores of the run are deleted, whatever happened before.

The report is printed, written to `bench-out/conformance/results.md` and `results.json`, and on
GitHub added to the job summary. The run exits with 1 on a divergence, a failure, a task that did
not reach its end, or a store left behind. A measurement never fails a run.

Why a plain Lune runner and not jest: the cases are plain functions with their own `expect`, and
the Lune spec runner already drives them. Jest would add a package manager, the jest packages in
the place, a second way to write an assertion and a report to translate back, to run fourteen
functions. The runner needs two tools the repository already pins, Lune and Rojo, and four Open
Cloud endpoints (save a place version, create and read a Luau execution task, write a data store
entry, list and delete data stores).

### Store names and cleanup

Every run has its own stores, named in one place (`bench/conformance/real/storeName.luau`,
requirement N3): `rbxpd-ci_<run id>_cases` and `rbxpd-ci_<run id>_probes`. The run id is
`gh-<GITHUB_RUN_ID>-<GITHUB_RUN_ATTEMPT>` on GitHub Actions and `local-<random>` anywhere else, so
two runs never share a key and a rerun starts from empty stores.

At the end the runner deletes both stores through Open Cloud, plus any other store the experience
lists under the run's prefix, and never a store of another name. Open Cloud documents a deleted
store as gone from the experience at once and removed for good after 30 days. If the runner is killed first, the
workflow's next step deletes them (`lune run conformance -- cleanup`, same run id); locally, run
`lune run conformance -- cleanup --run-id <id>` with the id the run printed.

### The measurements

Made in the same task, on the `probes` store. Three of them need a write that the server did not
make: while the task runs, the runner writes a rising count to two keys through Open Cloud, a
little more than once a second, for about a minute and a half.

| Measurement | For | What it does | Requests |
|---|---|---|---|
| `startupBudgets` | Q5 | Reads the request budgets a new server reports | none |
| `updateReadsCache` | the server's cache | Reads a key the runner changes, two seconds after a first read: plain `GetAsync`, what a transform is given, `GetAsync` without the cache | about 10 |
| `staleCacheCommit` | Q8 | Three rounds: read the key to fill the cache, wait 2.5 s while the runner writes it, read what the service holds through the key's versions, then `UpdateAsync` with a transform that returns a value built from what it saw. Keeps every value the transform saw, how many times it ran, what the call returned and what the key held after | about 15 |
| `rerunCost` | Q1 | An `UpdateAsync` whose transform burns 1.5 s while the runner writes the key, against the same call on a quiet key; budgets read around both | at most 4 |
| `callCosts` | Q4 | Budgets around a read, a write, an `UpdateAsync` committed, cancelled and with a transform that throws (does it raise?), a removal | 6 |
| `versionPerWrite` | Q6 | `Version` after each of three writes, `ListVersionsAsync`, `UpdatedTime` against the server clock; one more write after the hour when it is at most 75 s away | about 5 |
| `keyThroughput` | Q3 | Three writes of 1.6 MB to one key, 25 s each to return | 3 |
| `budgetRefill` | Q5 | Reads the budgets, waits 6 idle seconds, reads again | none |

How to read `staleCacheCommit`, round by round:

- `atomic`: the transform first saw the cached count, was run again on a newer one, and that
  result was committed. `UpdateAsync` is safe behind a stale cache; the fake is right.
- `stale`: the transform ran once, on the cached count, and the call returned that result as
  committed while the service held a newer count. An update was lost: `UpdateAsync` is not atomic
  within the cache window, and the fake and the requirements have to change.
- `refused`: the transform ran once on the cached count and the call raised. Nothing stale was
  committed, but the caller has to retry by itself.
- `fresh`: the transform was given a count newer than the cached one, so the cache was not used
  that time (it expired, or reading the versions refreshed it). Nothing learned.
- `unmoved`: the service still held the cached count. Nothing learned.

The exact error texts come for free: the store the cases use records every error a call raises,
and the report lists them.

What was shrunk or left out to stay cheap: Q2 and the rates of Q5 under load would need hundreds
of requests a minute, so they are not driven; `keyThroughput` stops at the first write that fails
or waits; the hourly version is only seen by a run started just before a UTC hour (dispatch it at
minute 57 or 58).

### Costs

One run is one saved place version, one task of about one to two minutes (five at most), about a
hundred and twenty data store requests from the server, at most 240 small writes through Open
Cloud, and
4.8 MB written to a key that is deleted with its store. The job takes a few minutes and is stopped
at 12.

### Triggering it

The workflow is `.github/workflows/conformance.yml`. It runs on `workflow_dispatch` and on a push
to main that touches the suite, the runner or the workflow:

```
gh workflow run conformance.yml --ref main
gh run watch
gh run download --name conformance-results
```

It reads three repository secrets, passed to the runner through the environment and to nothing
else: `ROBLOX_CI_API_KEY`, `ROBLOX_CI_UNIVERSE_ID` and `ROBLOX_CI_PLACE_ID`. The key and the ids
are never printed: the runner replaces them in everything it prints or writes, and the artifact
holds the report only.

### Running it yourself

Use an experience made for this and nothing else: the run saves a version of its place and
creates and deletes data stores in it. Create an Open Cloud API key restricted to that experience
with: data stores objects (create, read, update, delete, list), versions (list, read) and control
(list, delete); universe places write; Luau execution sessions read and write. Then:

```
ROBLOX_CI_API_KEY=... ROBLOX_CI_UNIVERSE_ID=... ROBLOX_CI_PLACE_ID=... lune run conformance
```

Keep the key in your shell or your secret manager, never in a file of this repository.

To see the report without Roblox, `lune run conformance -- simulate` runs the same task on the
simulated engine (`bench/cloud/createSimEngine.luau`) and prints the same tables, marked as
simulated. It checks the runner, not the service: the cases pass because the fake passes them,
and the measurements read as the fake behaves.

## The core on real servers

`lune run realcore` takes the core of the library (`src/core`, session mode) to real Roblox servers
and the real data stores. Until this suite the core had only run in the simulation, and its ports
over the engine (`createRobloxServices`) only against a fake engine.

### What runs

The runner builds the same place as the conformance suite, now with `src` and `bench/realcore` in
it, saves it as a version of the test place, and starts **three Luau execution tasks at once** on
that version: three real servers of one universe, on the same data stores. Each task runs
`bench/cloud/task/realcore.luau`, which builds the ports with the core's own
`createRobloxServices` and hands them to `runRole`, which plays the role in a thread of its own
(see "First results of the core suite" for why). Everything else is plain Luau, the same files
the simulation runs.

- **No player is needed.** A role drives sessions by record id through the public API of the core
  (`loadAsync`, `update`, `saveAsync`, `releaseAsync`, `exitsOpen`, the signals). `bindPlayers` is
  not exercised.
- **The tasks share nothing but the data stores and their clocks.** A role leaves a mark in a
  store of the run when a step is done, and the other waits for it with reads without the cache
  (`createSync`). Two tasks queued apart first wait for the first mark of each other; the third,
  which only joins `crashTakeover`, stays out when it finds the record already taken.
- **The timings are the production ones.** The durations of the protocol are constants of
  `SessionFormat`, not parameters of an instance: 30 s of lease, 5 s of takeover margin, 10 s
  between renewals. A whole run takes about 100 s with them (130 s in the simulation), inside the
  300 s of a task, so nothing was shortened: what is measured is what a game gets.
- **Failures are injected at the ports.** `createWire` wraps the ports the core is given and, key
  by key, cuts a server off (every call raises, nothing is sent), lets a write land and then
  raises, or holds a call back. The core runs unchanged behind it. This is how a real server plays
  a crash: for the data stores it is gone, while its threads live on and can still be asked what
  they believe. Ending the task instead would prove nothing, since nothing says a server stops
  with its task; the `taskEnd` measurement below looks at exactly that.
- **Every result is an event**: one line of JSON behind the prefix `REALCORE-RECORD`, with the
  wall clock of the server, its local clock and a count. Every signal of the core becomes one,
  every call of a role with its answer and its duration, every snapshot of a key (a read without
  the cache, with the stamp of the service), and everything the core reports. Servers and
  sessions are named by digests, never by their job id.

| Scenario | Roles | What is played |
|---|---|---|
| `handoff` | A, B | A loads, updates, saves and releases a player record and a world record; B then loads both and must read the data, without waiting |
| `releaseRequest` | A, B | B loads a record A holds. A must report the request at its next renewal, close its exits, save and release; B must acquire within a renewal period, a poll and 10 s of slack (24 s), with what A changed after its last save |
| `erroredSave` | A, B | A save of A lands and its call raises: it must answer `Unknown`, then be recognised as saved at the next write through `lastSession` and the revision. The release is made to raise the same way and must still be reported saved; B must find the record free |
| `leaseUnconfirmed` | A | The acquisition lands and raises, so the load adopts the record with no lease, and the write that confirms it is held back 3 s: the exits must be closed at every look until it is saved, and open after. A save that fails must close them again |
| `crashTakeover` | A, B, C | A is cut off without a release. B and C load the record: neither may get it before 35 s on its own clock. The exits of A must have closed by themselves before that. The first taker is then asked for the record by the second and hands it over. A, reconnected, saves: it must be refused, and the 1000 coins it believed in must never reach the key |

### What is judged

`judgeRun` reads the events of the three tasks and gives each scenario a verdict: **pass**,
**fail** with the evidence, or **inconclusive** (a role did not get that far, an injection did not
take, or two wall clocks are too close to order). Besides the check of each scenario, all five are
held to:

- **no two owners** (`checkOwners`): the spans in which two servers had their exits open on the
  same record never overlap. They are read on two wall clocks, so an overlap under 2 s is
  inconclusive, and a longer one fails;
- **the invariants of the record** (`checkRecords`), on the snapshots of its key put in the order
  of the stamps of the service: the epoch never goes down, an epoch has one owner, the renewal
  count never goes down within an epoch, no write by a non-owner (once an owner has written, the
  last write in the key is its own), and the key of a player record keeps its one user id;
- **takeover not before its bound**: the duration of the load of a taker, on the clock the core
  itself reads, is at least `LEASE_SECONDS + TAKEOVER_MARGIN_SECONDS`.

An error the core reports through `report.fail` (a defect, never an outcome) fails the run. The
`taskEnd` measurement is never a verdict: A leaves one record held when its task ends, and B reads
the key 25 s later. Released means the server ran `BindToClose` when its task ended; still renewed
means it lived on; untouched means it stopped without a word.

`judgeRun.spec.luau` proves the judge bites: the events of a good run, changed in one place the way
a broken protocol would have sent them (a takeover at 34 s, exits open on two servers, a stale
save accepted, an epoch going down, an update lost, a landed save resolved as failed), fail the
scenario they belong to. The same scenarios run in Lune on simulated servers
(`simulateCoreTasks`), which is what `lune run realcore -- simulate` and the specs use: the suite
passes there before it is sent anywhere.

### Store names and cleanup of the core suite

The stores of a run come out of the core's own naming function (requirement N3), for the game
`rbxpd-ci`, the environment `test`, and the run id as the test run:
`rbxpd-ci.player.test.v1.r<run id>`, the same with `world`, and with `sync` for the marks. The run
id is the one of the conformance suite (`gh-<run>-<attempt>` or `local-<random>`). At the end the
runner deletes these three, plus any other store the experience lists that the naming function
built for that run, and never a store of another name. The next step of the workflow does it again
for a runner that was killed (`lune run realcore -- cleanup`, same run id).

Nothing identifies the experience in what is printed or kept: the key and the ids are replaced in
every line, the report names servers by digest, and the artifact holds the report and the events
only. The player records use made-up user ids (`1234567890` and the five after it): no player is
involved, and the keys are deleted with their stores.

### Triggering the core suite

It is the job `real-core` of `.github/workflows/conformance.yml`, which runs after `real-datastore`
and never beside it (both save a version of the same place):

```
gh workflow run conformance.yml --ref main -f suite=core     the core only
gh workflow run conformance.yml --ref main                   both suites
gh run watch
gh run download --name core-results
```

It reads the same three secrets and needs the same key as the conformance suite. One run is one
saved place version, three tasks of two to three minutes, about 150 data store requests a server,
and three small stores that are deleted. Locally, with the key in the environment:
`lune run realcore`; without one, `lune run realcore -- simulate [--seed <n>]`.

### What the core suite cannot tell

- **One run is one interleaving.** The simulation sweeps seeds; here a scenario is played once a
  run, at the pace the service answers that day.
- **A crash is a cut wire.** The server that "crashes" still runs, which is the harder case for
  the lease (it can still act) and says nothing of what a real crash does to a write in flight.
- **Nobody freezes.** A task cannot stop the threads of its server and resume them.
- **Two clocks.** "No two owners" compares wall clocks of two servers, with 2 s of tolerance. The
  takeover bound and the lease of the holder are each read on one clock and need none.
- **No player, no shutdown with players, no budget pressure**: a server with no player has the
  smallest request budgets, and the run stays far below them.

### First results of the core suite

**Run 1** (`gh-46504263721-1`): the five scenarios pass, the library reported no defect, three
distinct servers, the three stores deleted. The run is marked failed for one reason, outside the
protocol: task C ran until its timeout (below).

| Scenario | Measure | Real run 1 | Bound |
|---|---|---|---|
| `handoff` | gap between the two owners, player and world | 1.2 s, 1.6 s | none |
| `handoff` | load of the taker | 0.25 s, 0.32 s | no wait |
| `releaseRequest` | gap between the two owners | 3.8 s | |
| `releaseRequest` | load of the taker, from its first call | 11.4 s | 24 s |
| `releaseRequest` | from the holder's exits closing to its release | 0.25 s | |
| `erroredSave` | gap between the two owners, load of the taker | 3.4 s, 0.32 s | |
| `leaseUnconfirmed` | exits closed after the adoption, until the confirming save | 4.75 s, 19 looks of 19 | 3 s held back |
| `crashTakeover` | takeover by the first taker (B) | 35.6 s | 35 s at least |
| `crashTakeover` | exits of the cut holder closed, after the cut | 8.4 s | before 35 s |
| `crashTakeover` | load of the second taker (C), asked and handed over | 47.8 s | |
| `crashTakeover` | stale save of the holder once reconnected | `NotOwned` | refused |
| `taskEnd` | record left held when the task ended | released 0.4 s after the end | |

What they show:

- **The protocol holds on the real service, with the production timings.** The takeover came 0.6 s
  after its bound of 35 s, on the taker's own clock; the cut holder closed its exits by itself 8.4
  s after the cut, long before anyone could take the record; its seven saves while cut answered
  `Unknown`, and the one after the wire came back was refused (`NotOwned`, `sessionLost`), so the
  1000 stale coins never reached the key. No two owners, no epoch going down, no write by a
  non-owner, in every snapshot.
- **A release on request is quick**: the holder noticed the request at its next renewal, and its
  release landed 0.25 s after its exits closed. The taker loaded in 11.4 s, under half its bound.
- **A handoff costs one to two seconds** between the release of one server and the load of the
  next, and a load of a free record a third of a second.
- **A landed save whose call raised is recognised** (`erroredSave`), and the injected failure of
  `leaseUnconfirmed` is the only `Failed` of the run: the spurious `Failed` the simulation showed
  once (a cached read between two saves) did not happen.
- **The end of a task shuts its server down.** The record A left held was released 0.4 s after the
  last event of A, by the stamp of the service read against A's wall clock: the server ran
  `BindToClose` as soon as the task ended, and the core released.

The unknowns the suite was written to settle:

- **Three tasks, three servers**: yes. The three digests differ.
- **`JobId`**: real on all three (no made-up id), `IsStudio` false, and the place version is the
  build.
- **Store names with dots** (`rbxpd-ci.player.test.v1.r<run id>`): accepted. Every load, save and
  read went through, and the three stores were listed and deleted.
- **The queue**: the three tasks started within 0.7 s of each other by their wall clocks; A found
  the mark of B at once and B found the mark of A at its first poll (2.3 s). The 90 s of the
  barrier are far more than needed. A task reported its end 2 to 5 s after its last event,
  including the 2 s between two polls of the runner.

**Why task C ran until its timeout.** C ended its role at 72 s and its task was stopped at 292 s
(`DEADLINE_EXCEEDED`). Its last call was `releaseAsync`, which waits on a gate of the core, and a
gate wakes its waiters with `coroutine.resume` from the thread that opens it, here the lane of the
session. The main thread of the task was then running inside that `coroutine.resume`: when it
returned, its results went back to the lane's thread, not to the engine, which never learned that
the script had ended. A and B ended on a read of the data stores, which the engine resumes, and
their tasks completed. The fix is in the suite: `runRole` plays the role in a thread of its own,
and the main thread only waits for it with `task.wait` (`runApart`, whose spec plays both cases).
The same property of the gate touches a game in one place: `closeSessions` is the `BindToClose`
callback, and it returns on the thread of the last session to end. Whether the engine then waits
for the full 30 s is not known (design, section 16).

## Known limits

- **The services are models.** Latency is a uniform draw; errors are injected, never emergent;
  there is no partial outage by region, no slow degradation, no `ListKeysAsync`, no ordered
  stores, no MemoryStore. The read cache is modelled from one run on the real service: its
  lifetime is drawn between 0 and 4 seconds, and whether a missing key is cached is not known (the
  fake does not cache it).
- **A freeze is all or nothing.** Every thread of the server stops and its clocks run on. A server
  whose Luau threads stall while the engine still answers the network is not modelled, except by
  the buffered-messages variant.
- **The unnoticed departure is a worst case.** While a server believes a player present, the test
  game keeps acting on the profile, as server-driven systems would. A real player cannot act on a
  server they left, so the P2 counts say what could leave a stale profile, not what a typical
  session would lose.
- **The test game is one game.** Its transfers are done by hand and its deposits debit before they
  write, so on a library without transactions the T1, T4 and I1 breaches measure the game's
  exposure during the library's failure windows, not a defect in the library's own writes.
- **Budgets are rarely the limit here.** Scenarios have at most fifty players and few servers. No
  scenario yet drives the experience budget to exhaustion under a library.
- **Time is coarse.** A frame is 1/30 s and the library's frame loops see it. Windows shorter than
  a frame are not resolved.
- **Seeds, not proofs.** A sweep explores the interleavings its seeds draw. A scenario that passes
  forty seeds can fail the forty-first; the handoff protocol also needs its TLA+ specification.
- **One language runtime.** The library runs on Lune's Luau, not on Roblox's build of it.

## Layout

```
.lune/bench.luau, .lune/spec.luau   the commands
bench/sim                           scheduler, clocks, servers, world, history
bench/fakes                         data stores, budgets, faults, messaging, engine globals
bench/conformance                   the data store conformance suite
bench/conformance/real              what runs on a Roblox server: harness, measurements, records
bench/cloud                         the Open Cloud runner that takes both suites there
bench/realcore                      the core on real servers: roles, wire, marks, judge
.lune/conformance.luau, realcore.luau   their commands
conformance.project.json            the place they build
bench/adapters                      the adapter interface and the adapters
bench/game                          the test game and the platform
bench/invariants                    the checks
bench/scenarios                     the scenario runner, the sweep, the stories
bench/reference/profilestore        the baseline library (third-party)
bench/spec                          the tiny spec runner's helpers
```

One function per file, named after it; types in `*Types.luau`, constants in `*Format.luau`; specs
next to what they test as `<name>.spec.luau`.
