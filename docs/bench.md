# The fault-injection bench

A deterministic simulation, in Lune, of a Roblox experience: several game servers, the data
stores, MessagingService, players and purchases, in virtual time. A player-data library runs in it
unmodified, a small test game moves value on top of it, failures are injected, and invariants are
checked on the whole recorded history. The same seed gives the same history, byte for byte.

The bench comes before the library: a guarantee of `docs/requirements.md` is kept when its scenario
and its invariants pass here, not when the code compiles. It is first run against ProfileStore, as
a baseline: see `docs/bench-baseline.md`.

A simulated bench only tests its simulations. What it cannot tell is listed under
[Known limits](#known-limits); a trial on real servers stays a separate step.

## Running it

Install the toolchain with `rokit install` (Lune 0.10.4), then, from the repository root:

```
lune run spec                                   every spec under bench/
lune run spec -- fakes                          the specs whose path contains "fakes"
lune run bench -- list                          the scenarios
lune run bench -- replay frozenServer 4         one scenario, one seed
lune run bench -- sweep --seeds 40              seeds 1 to 40 of every scenario
lune run bench -- sweep --seeds 40 --scenario soup --adapter naive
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
`--!nocheck`, and is left out of formatting too.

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
  experience budget fails rather than queues; the per-server request rate.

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

- `UpdateAsync` is a read, the transform run on the server, then a write that only commits if the
  key was not written meanwhile; otherwise the transform is run again on the new value. Returning
  nil cancels. A transform that throws or yields cancels without an error.
- A value is copied when the call is made and again when it is read. What a real data store refuses
  or silently changes is refused: a number that is not finite, a function, a table with mixed keys
  or holes, a table that contains itself, a key name over 50 characters, a value over 4 MB.
- One version per key and per UTC hour: the first write of an hour opens a version and keeps the
  previous hour's last value; later writes of that hour replace the value in place.
- Budgets: per experience and per minute, reads 300 + 40 x players and writes 300 + 20 x players,
  `UpdateAsync` drawing on both; a request over it fails. Per server, 60 + 40 x its players per
  minute for each of reads and writes; a request over it waits in a queue of 30, and the next one
  fails at once. Per key, 4 MB of writes a minute.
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

Our own library will be a third adapter, and the place where the interface grows named
operations.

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
| `transactionInterleaved` | T2 | A gift through the library's transaction, with a crash, a concurrent writer or a contender injected at the step the seed picks. Not applicable to a library without transactions |
| `soup` | several | Twenty minutes of everything on three servers and ten players |

## The data store conformance suite

The fake data store is only worth what it shares with the real one. `bench/conformance` states that
shared behaviour as cases that can run against either:

- a case is a plain function `(harness, expect)` in `bench/conformance/cases`, listed in
  `conformanceCases.luau`; it uses no Lune and no Roblox API;
- the harness (`ConformanceTypes.Harness`) gives it store handles behind the port, unique keys,
  `spawn`, `wait`, the service time and the versions of a key;
- what only a fake can do is an optional capability the case declares in `needs`: `faults`
  (`failNext`) and `limits` (limits small enough to reach).

In Lune, `conformanceCases.spec.luau` runs every case on the fake. On a real Roblox server (a jest
suite run through Open Cloud Luau Execution, later and from elsewhere), a runner loops over the same
list with a harness built on `DataStoreService`, `task` and `ListVersionsAsync`, and skips the
cases whose `needs` it cannot provide. Nothing in this repository talks to Roblox.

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
| `hourlyVersions` | yes, slow: it waits for the next UTC hour |
| `committedWriteThenError` | no: needs `faults` |
| `errorBeforeWrite` | no: needs `faults` |
| `experienceBudgetThrottles` | no: needs `limits`; on a live experience it would burn the budget every server shares |
| `serverQueueOverflows` | no: needs `limits`, for the same reason |
| `keyThroughputLimit` | no: needs `limits`; possible on a throwaway key with 4 MB writes, not written yet |

To measure on the real service, because fakes disagree and the documentation does not say:

- whether an `UpdateAsync` whose transform is run again draws on the budgets again (here: no);
- whether a request over the experience budget fails or waits (here: fails at once);
- whether a write over the per-key throughput fails or waits (here: fails);
- whether a cancelled `UpdateAsync` still costs a write (here: it costs both at the call);
- the per-server rates and the size of the start-up burst (here: 60 + 40 x players, one minute's
  worth at the start);
- whether `Version` changes at every write or only with the hourly version (here: hourly);
- whether MessagingService delivers to a server that resumes after a freeze.

## Known limits

- **The services are models.** Latency is a uniform draw; errors are injected, never emergent;
  there is no partial outage by region, no slow degradation, no DataStore cache
  (`GetAsync` always reads the service), no `ListKeysAsync`, no ordered stores, no MemoryStore.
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
bench/adapters                      the adapter interface and the adapters
bench/game                          the test game and the platform
bench/invariants                    the checks
bench/scenarios                     the scenario runner, the sweep, the stories
bench/reference/profilestore        the baseline library (third-party)
bench/spec                          the tiny spec runner's helpers
```

One function per file, named after it; types in `*Types.luau`, constants in `*Format.luau`; specs
next to what they test as `<name>.spec.luau`.
