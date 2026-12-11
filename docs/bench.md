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

Install the toolchain with `rokit install` (Lune 0.11.2), then, from the repository root:

```
lune run spec                                   every spec under bench/ and src/
lune run spec -- fakes                          the specs whose path contains "fakes"
lune run spec -- --watchdog 30                  a file may stay suspended 30 s instead of 120
lune run bench -- list                          the scenarios
lune run bench -- replay frozenServer 4         one scenario, one seed
lune run bench -- sweep --quick                 the quick tier: 5 seeds of the scenarios that matter most
lune run bench -- sweep                         the full sweep: seeds 1 to 40 of every scenario
lune run bench -- sweep --seeds 10 --scenario soup --adapter naive
lune run bench -- sweep --cache off             the same sweep with the read cache of the servers off
lune run bench -- sweep --jobs 1                the same sweep in this one process
lune run bench -- fingerprint --adapter naive   a digest of the history and of the report of every run
lune run bench -- explore transactionInterleaved --adapter kura
                                                every combination of the story's own draws, seed 1's timings
lune run bench -- explore transactionInterleaved --adapter naive-transact --seeds 40 --shrink
                                                the same, which cases seeds 1 to 40 meet, the first breach shrunk
lune run bench -- replay frozenServer 4 --shrink   one seed, its failure shrunk to a replay token
lune run bench -- replay transactionInterleaved --adapter naive-transact --tape v1:1:
                                                the case a token holds
lune run bench -- explore --adapter kura        the explore tier: every scenario, explored
lune run transactions -- explore transactionInterleaved
                                                the same on the scenarios of the transactions module
lune run conformance -- simulate                the conformance report, from the simulated engine
lune run conformance                            the conformance suite on the real service (needs a key)
lune run realcore -- simulate                   the core on real servers, from simulated servers
lune run realcore                               the core on real Roblox servers (needs a key)
lune run immutability                           the immutability study in Lune (docs/immutability.md)
lune run immutability -- cloud                  the same study on real servers (needs a key)
lune run overhead                               what each library keeps in a record (Record overhead)
```

- `replay` prints every violation and the measures of the run, and writes the whole history to
  `bench-out/<adapter>-<scenario>-<seed>.history.txt`, one event a line. A seed that fails in a
  sweep fails the same way when replayed.
- `sweep` prints, per scenario, the violations by requirement id, the longest and median stale
  window, the data lost and the seeds to replay, and writes the same to
  `bench-out/sweep-<adapter>.md` (`-quick.md` for the quick tier). It exits with 1 when a
  guarantee was breached, and with 3 when a run failed (see [Speed](#speed)) or when the bench
  itself raised an error, which Lune alone would end with 1, the code of a breach.
- `spec` runs each spec file in a thread of its own, and its main thread only waits for it with
  `task.wait`. It ends with the line `<n> passed, <n> failed, <n> unfinished, of <n> tests started
  in <n> files`, and exits with 0 only when every file finished and every test passed: 1 when a
  test failed, 3 when a file did not finish (an error escaped every test, or the file was still
  suspended after the watchdog, `SpecFormat.WATCHDOG_SECONDS`), each such file listed under the
  summary with the test it was in, and 2 when no spec file matched. On success the runner lets
  Lune end by itself, so a thread a test left behind that throws later still makes it exit with 1.
  Before, a test that suspended its thread with nothing to resume it left Lune with nothing to run:
  it exited with 0 before the summary. A test declared once its file is over (from a thread the
  file left behind) raises in that thread instead of running, so Lune exits with 1: its result
  would come after the counts. The fixtures of `bench/spec/fixtures` (skipped by a normal run, by
  that path only: other folders named `fixtures` are collected) reproduce each case, in this
  process and through the command (`specCommand.spec.luau`). A thread that never yields is the one case no watchdog in the process can see: the job's time limit
  ends it, and fails it.
- A sweep splits its seeds over worker processes: `--jobs` of them, one per core and at most 8 by
  default and no more than the free memory holds, started with `--lune <program>`, else the
  program the `LUNE` environment variable names, else the Lune binary rokit installed (never its
  shim), else `lune` on the path. Its report is the one a single process writes, byte for byte.
- Adapters: `profilestore` (the default), `profilestore-60` (the same with an auto-save every
  60 seconds), `kura` (the core of this repository), `naive`, `naive-transact` and `naive-modules` (the deliberately broken module and its
  variants, see below).
- `explore` and `replay --tape`: see [Exploring a story's draws, and shrinking](#exploring-a-storys-draws-and-shrinking).
  `explore` exits with 1 when a run breached, 3 when a run threw.
- `bench-out/` is ignored by git.
- The specs of `bench/sweep` start worker processes too, found the same way: Lune must be
  installed by rokit, on the path, or named by `LUNE`.

**When each sweep is run.**

| Tier | Command | When | Takes |
|---|---|---|---|
| Quick | `sweep --quick --expected`, on `kura`, `profilestore` and `naive-modules` | After every change while developing, and in CI on every push | 5 s with 8 workers, 23 s in one process |
| Full | `sweep`, on every adapter, and once with `--cache off` | Before a merge, and after any change to the model, the game or the checks | 1 to 1.5 min per adapter with 8 workers, 6 min for all of them |
| Fingerprint | `fingerprint` before and after, on every adapter | After a change meant only to make the bench faster: every line must stay the same | 7.5 min for every adapter, 8 processes at once |
| Explore | `explore --seed <n>` with no scenario, on `kura`, for seeds 1 to 3 (`--max-runs` bounds a soup), and `lune run transactions -- explore <scenario> --seed <n>` for each story of the module that draws | In the background on the second PC, after a change to a story, to the transactions or to the protocol; never blocks a merge | not measured yet: one process, one run per case (24 runs in 8.8 s for `transactionInterleaved` on `kura`) |

The quick tier (`SweepFormat.QUICK_SCENARIOS`) keeps one or two scenarios per guarantee of the
core, the cheap ones where there is a choice, and the soup, with the announced restart on a slow
store (E8), the reserve of the budget (E3) and a rejoin at every step of a release; the long
outages and departures, the large values and most scenarios of the modules wait for the full
sweep. A heavy sweep runs as
one job holding one CPU slot of the second PC: its workers are its own.

Type analysis, formatting, lints and commit messages, as the specs do not run them:

```
lune setup                                      once: the Lune type definitions, in the home directory
lune run analyze                                strict analysis under the old solver, then the new one
lune run analyze -- new                         one solver only: old or new
stylua --check src tools bench .lune
selene src tools bench .lune
lune run commits                                the messages of the commits origin/main does not have
lune run commits -- <base> <head>               the messages of the commits of <head> not in <base>
```

`lune run analyze` (`.lune/analyze.luau`) runs `luau-lsp analyze --platform=standard` on `src`,
`bench` and `.lune`, once per type solver (`LuauSolverV2` off, then on), with the type inference
limits the games analyse with, and fails on any diagnostic: there is no baseline of known errors.
`lune run commits` (`.lune/commits.luau`) hands each message to `committed --commit-file` with
`committed.toml`, merge commits included.

**The check workflow** (`.github/workflows/check.yml`) runs all of this on GitHub's runners on
every push to any branch and on every pull request, with no secret, in four jobs at once:

| Job | Runs | Fails on |
|---|---|---|
| `specs` | `lune run spec` | any exit code but 0: a failed spec (1), a spec file that did not finish (3) |
| `analysis` | `lune setup`, `lune run analyze -- old`, `-- new`, `stylua --check`, `selene` | any diagnostic; every step runs even when an earlier one failed |
| `commits` | `lune run commits -- <base> <head>`: the commits of the pull request, or those the push added (from origin/main for the push that creates a branch) | a message `committed` refuses |
| `bench` | the quick sweep with `--expected` on `kura`, `profilestore` and `naive-modules`, 4 workers, reports kept as an artifact | a breach outside the list of expected breaches (exit 1), a run that crashed or hung, or an error of the bench itself (3), or a refused command (2) |

A breach fails the `bench` job unless the list of expected breaches holds it
(`bench/sweep/ExpectedBreachFormat.luau`, section "Expected breaches" below). Only the baselines
have entries there: they breach some guarantees by design, and the reports say which. The core has
none, in any mode, since the test game moves no value by hand on it: a duplication or a lost item
in the core turns CI red. The job runs only where `.lune/bench.luau` has the quick tier; elsewhere it
says so and passes. A newer push to a branch cancels the run of the older one, except on main.

**Expected breaches.** `bench/sweep/ExpectedBreachFormat.luau` lists, by adapter, scenario and
requirement id, the breaches the baselines make by design: 173 entries over `profilestore`,
`profilestore-60`, `naive`, `naive-transact` and `naive-modules`, taken from their 40-seed full
sweeps on the tree with the rest pass, the T1 of a vanished item and every scenario of batch 4
(2026-12-01, `--jobs 4`: 150, 167, 92, 231 and 275 s). `CHECK` stays listed for `corruptSlice` on
the three naive adapters: they write over a record they cannot read, and its coins no longer add
up. `sweep --expected` reports a breach
the list holds for its adapter and lets it through; any other breach is listed with its seeds
under "breaches outside" in the report, and the sweep exits with 1 (`unexpectedBreaches`). The
core has no entry, in any mode. An entry only lets a breach through, it never asks for one, so a
baseline that stops breaching keeps its entries until the list is taken again from new full
sweeps; a new scenario or a new check that makes a baseline breach something else fails the sweep
until it is listed. The 40-seed sweep of GitHub run 48810386790 added three: `P1` of `matchEnd` on
`naive` and `naive-modules` (a write by a server that no longer held the record) and `I1` of
`lateAcquire` on `naive-modules` (an item held by two players), both adapters holding no lock that
keeps the other server out. The quick tier with `--expected`: see "With the rest pass" in the
section on the core for what `kura` still breaches.

`.luaurc` sets strict mode for the whole repository and maps `@lune` to the definitions
`lune setup` installs in the home directory. The bench passes the strict analysis of luau-lsp
1.69.0 with no error under both solvers, and uses nothing only the new one knows (no type function,
no `read` or `write` property). The one file that is not analysed is the third-party library
(`bench/reference/profilestore/ProfileStore.luau`): it is kept byte for byte, starts with
`--!nocheck`, and is left out of formatting and lints too. The two scripts of the Luau execution
tasks, `bench/cloud/task/main.luau` and `realcore.luau`, are `--!nocheck` as well: they are the
files that name Roblox globals, which the standard platform does not know. In `src`, only
`findRobloxEngine` names them; the analysis declares the five it reads
(`.lune/definitions/robloxGlobals.d.luau`, design 3.1).

## Exploring a story's draws, and shrinking

`bench/explore`. A story puts what it is about in a few small draws of the scenario stream: what
to inject, at which write, on whom. `explore` runs the story once for every combination of them,
depth first, the seven other streams seeded by `--seed` (1 by default): the timings are those of
one seed, the injection points are all of them. Where the idea comes from: point 1 of
[the review of sert](#reuse-of-serts-simulation-ideas-weighed-and-built).

- **The explored stream** (`bench/sim/createTapePrng`). An `integer(a, b)` of at most 8 values
  (`SimFormat.CHOICE_WIDTH_MAX`) is a choice of that width, a `chance` strictly between 0 and 1 a
  choice of two (1 is true); a wider `integer`, every `range` and every `next` take the middle of
  their range. Only the scenario stream is replaced (`RunOptions.scenarioRandom`, the fourth
  argument of `runTradeScenario`); a seeded run draws exactly what it drew before, as
  `fingerprintRun.spec` holds.
- **The walk** (`exploreScenario`, `nextPrefix`). Each run records its choices, value and width;
  the next run keeps the prefix up to the last choice that has a value left and moves that one.
  Bounded by `--max-runs` (`ExploreFormat.MAX_RUNS`, 1000) and by 64 choices a run, past which a
  choice takes its first value.
- **The report** (`formatExplore`) lists the runs that breached a stated requirement with their
  choices (`[1 4 0]`: the second injection, at write 4, on the first target), the runs that threw,
  the runs that made fewer choices than the deepest (a draw the story never reached), and the runs
  where no injection fired while others had one (the story's `injection` events). `--seeds 40`
  also runs seeds 1 to 40 as a sweep does, records the choices an explored stream would have made
  of their draws (`createRecordingPrng`), and tells which explored cases they met.
- **The tape.** Every draw of the scenario stream is a 32-bit integer over 2^32, one per call, so
  the integers a run drew are its tape, and `createReplayPrng` replays it; past its end it draws 0.
  An explored run records the integer a seeded stream would have drawn for each of its values.
- **Shrinking** (`shrinkTape`, `--shrink` on `explore` or on a seeded `replay`). On the first run
  that breached, each draw is lowered to 0, its smallest value, and the tape replayed; the change
  is kept while the same requirement id is still breached, else the draw is halved toward 0 four
  times; passes go on until one lowers nothing, 200 runs at most. A draw left above 0 is one the
  failure needs. The result is printed as a token, `v1:<seed>:<draw>,<draw>,...` in hexadecimal
  without its trailing zeros, and `replay <scenario> --tape <token>` runs it again.

**Measured on `transactionInterleaved`** (2026-12-11, this PC, `explore --seeds 40` on the clean
tree and with each mutant applied by `lune run mutate`). The story exists twice: in the bench
(`lune run bench`, adapter `kura`: 3 injections, writes 0 to 3, 2 targets) and in the scenarios of
the transactions module (`lune run transactions`, library `ours`: crash, writer, freeze, leave,
writes 0 to 6, 2 targets, the target irrelevant to a crash or a freeze: 56 combinations, 42
distinct cases); the review below counted the second.

| | Transactions bench, `ours` | Bench, `kura` |
|---|---|---|
| Runs of one exploration, every combination | 56 | 24 |
| Wall time of the exploration (Lune's start apart) | 5.2 s | 8.8 s |
| Explored cases seeds 1 to 40 meet (combinations) | 29 of 56 | 18 of 24 |
| Distinct cases they meet | 25 of 42 | 14 of 16 (the contender always takes player 1002) |
| Cases where the injection never fires | 0, explored or seeded: every write of server A counts, the trade's or a later save's, so write 6 is always reached | 0, explored or seeded |

The seven mutants of the story's patterns (`CommitBeforeAllPrepared` 2, `LiftWithoutAbort` 5),
killed by this scenario alone, by exploration (seed 1's timings) or by seeds 1 to 40:

| Mutant | Transactions bench: explored | seeds | Bench, `kura`: explored | seeds |
|---|---|---|---|---|
| 14 `mergeTransaction`, `LiftWithoutAbort` | no | no | no | no |
| 17 `readZone`, `LiftWithoutAbort` | no | no | no | no |
| 27 `decide`, `LiftWithoutAbort` | run 3 of 56; 4 runs breach | seed 16; 4 seeds breach | no | seed 16; 3 seeds breach |
| 61 `settleSave`, `CommitBeforeAllPrepared` | no | no | no | no |
| 86 `runTransaction`, `CommitBeforeAllPrepared` | no | no | no | no |
| 109 `resolveLoad`, `LiftWithoutAbort` | run 9 of 56; 2 runs breach | no | run 3 of 24; 2 runs breach | seed 21 only |
| 112 `resolveLoad`, `LiftWithoutAbort` | no | no | no | no |

Every one of the seven makes the specs fail (docs/transactions.md, "Mutation"); this table is
what `transactionInterleaved` alone does. The other stories of the two patterns
(`frozenCoordinator`, `prepareFails`, `absentParticipant`) were not explored here.

**Verdict on this scenario.** Exploration pays, a little: on the transactions bench it kills
mutant 109, which forty seeds miss, and mutant 27 at its third run instead of the sixteenth seed;
with the naive transaction it finds the breach in 5 distinct cases (crash at write 1, freeze at
writes 1 and 2, a leave at writes 0 and 1 of the second player) where the forty seeds meet 2.
It is not a replacement for seeds: on the bench, mutant 27 breaches at the cases `[0 1 0]` and
`[0 1 1]` with the timings of seeds 16, 37 and 40, never with seed 1's, so one seed's timings
miss what three seeds' meet. Explored again with the timings of seeds 2, 3 and 4, it kills
mutant 27 with seeds 2 (run 3) and 3 (run 5, a crash at write 2), not with 4: two seeds of
timings times every case (27 runs) find it where the sweep needs sixteen seeds. Exploration is
for the injection points, seeds for the timings; the explore tier runs a few `--seed` values.

**Shrinking.** On the naive transaction, the first breach of the transactions bench (run 3, a
crash at write 1) shrinks on I1 in 15 runs to `v1:1:0,0,25b6db6c`: every draw at its smallest but
the write, which stays 1, so the crash at write 1 is what the failure needs. The bench's first
breach of `naive-transact` (a T4 with a writer at write 0) shrinks in 7 runs to `v1:1:`, every draw
0: a crash at write 0 with the shortest sleeps, whose T4 is a deposit credited without its debit.
Shrinking keeps the requirement id, not the mechanism. `bench/explore/shrinkToToken.spec.luau`
proves the loop on that case: explored, shrunk, the token read back and replayed.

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

## Reuse of sert's simulation: ideas weighed and built

sert (https://github.com/kohltastrophe/sert, MIT, v0.4.0, read at commit `d120753` of 2026-12-08)
is a test framework for Roblox whose `sert.sim` runs several servers and clients in virtual time
over faked cloud services, after FoundationDB's simulation testing and TigerBeetle's VOPR. We read
`docs/sim.md`, `src/sim` (`init.luau`, `world.luau`, `fabric.luau`, `spec.luau`,
`linearize.luau`), the exploration loop of `src/engine/scheduler.luau` and the models of
`src/engine/datastore.luau` and `memorystore.luau`. We did not run it: this repository runs no
third-party code, and at that commit the project was a month old with one author. Nothing was
copied. An idea taken is rewritten here and credited in this section, as for KeepBlox.

Six ideas were weighed against what the bench already does, starting from the
[Known limits](#known-limits). Built so far, from points 4 and 5 (rows 1, 5 and 8 of the table
at the end): the fault kinds `lateCommit` and `rerunTransform`, a server clock that jumps, the
story `lateOldSave` with the bench mutant of `Session_NoRevisionGuard`, and the swarm soups
`soupSwarm` and `tradeSoupSwarm`.

### 1. Every interleaving within a bound (`sert.sim.explore`)

**sert.** Every nondeterministic draw of a run (the order of threads due at the same instant, a
latency, whether a fault fires) goes through one chooser (`Scheduler.choose`). `explore` swaps the
seeded chooser for a depth-first enumerator: a run records the value and the width of each choice,
the next run keeps the prefix and moves the last choice that has a value left, until no prefix is
left. It is bounded by `maxChoices` (64 by default; past it every choice takes its first value),
`maxRuns` (10,000) and `maxBranch`, and can prune a prefix whose world state (a hash of the stores
and the scheduler) was already explored. Its `coarse` mode, which `explore` turns on, gives a
latency two values and stops the frame loops: that is what keeps the tree finite.

**The bench.** Every draw goes through one of eight seeded streams (`createPrng`): scheduler ties
(a random key per sleeper), latency and cache lifetime (continuous), faults, the scenario, the game.
A sweep runs seeds 1 to 40. The TLA+ specifications (`spec/README.md`) already check the handover
and the transactions on small models; what they do not cover, by their own limits, is the Luau
code. That is what an exploration of the bench would cover.

**Verdict: worth it, on the scenario's own draws first. Built** (`lune run bench -- explore`,
[Exploring a story's draws, and shrinking](#exploring-a-storys-draws-and-shrinking)): on
`transactionInterleaved` forty seeds meet 25 of the 42 distinct cases, as expected, and the
exploration kills one mutant they miss and another in 3 runs instead of 16 seeds; it misses one
the seeds kill with other timings. The reasoning that led there: enumerating every draw is out of reach:
a run makes hundreds of latency and tie draws, and a continuous draw has no width. But a story
puts what it is about in a few integer draws of the scenario stream: what to inject, at which
write, on whom. `transactionInterleaved` draws an injection among 4, a write among 7 (0 to 6) and
a target among 2: 56 cases, 42 distinct (the target does not matter to a crash or a freeze).
Forty seeds draw them independently, so a sweep is expected to meet about 25 of the 42: a writer
or a departure at a given write is missed with probability (55/56)^40, about one in two.
Enumeration plays all 42 in 56 runs. About half of the story files draw from the scenario stream
with `integer` or `chance`.

A proof within a bound means here: every combination of the enumerated draws, with the timings of
one seed. It covers the injection points, not the timings; those stay with the seeds and with
TLA+.

### 2. Shrinking a failing case

**sert.** `sert.sim.vopr` generates its commands and fault schedule from a byte tape (as Hypothesis
does). On a failure it shrinks the tape (fewer bytes, smaller values) while the run still fails,
prints the timeline of the smallest case once, and gives a `v1:` token that replays that one trial.

**The bench.** `bench -- replay <scenario> <seed>` replays the whole seed, prints the violations and
writes the full history. A story is scripted: its shape is fixed and only its draws vary, so there
is no sequence of commands to shorten, except in the soups (`soup`, `tradeSoup`).

**Verdict: worth it after point 1, not before. Built** on the tape of point 1 (`shrinkTape`,
`--shrink`, `replay --tape`): a crash at write 1 of the naive transaction shrinks in 15 runs to a
token where every draw but the write is 0. It needs the same tape as point 1 (a stream that
reads its draws from a list instead of a xorshift), and then a loop: lower one draw to its
smallest value, rerun, keep the change while the same requirement is breached. On a scripted
story the shrunk tape says which draws matter (the injection at write 3, every latency at its
minimum), which is most of what a reader of a long history looks for. The token is the tape.
Without the tape it would mean rewriting every story as commands: not worth it.

### 3. Linearizability (`sert.sim.linearizable`): built

**sert.** A recorder stamps each operation with its call and return times. A Wing and Gong search
(as in Porcupine) looks for one sequential order, consistent with real time, in which a sequential
model gives every recorded answer. It splits the history by key, remembers states it has seen,
and on a failure narrows the conflicting operations and draws their intervals. Every operation has
a return time and a result: an operation whose outcome is unknown has no place in it.

**The bench, before.** `checkShared` judges the settled state of `sharedBank`, `sharedCounter` and
`sharedMembers`: the bank is the sum of its ledger, each move counted once, the members agree with
the records. It does not judge each answer a server was given.

**Verdict: worth it, on the shared mode only, and built (`checkSharedAnswers`, P6).** A record in
a session has one writer, so its history is sequential by construction. The shared key (P6) is the
one object several servers write at once, and its answers (done, refused, `Unresolved`) are what a
settled check misses: a withdrawal refused while every possible order had the funds leaves the bank
whole. The decision key of trades is the other candidate, but TLA+ already covers its protocol.

What was built, from the published algorithm and sert's description of it, with no code taken:

- **The search** (`bench/libraries/searchLinearization`): the calls and returns in one list, an
  operation placed when the model gives its answer on the current state, undone at a return it
  could not pass; a pair of the operations placed (a bit set) and the model's state is explored
  once (Lowe's memo, as in Porcupine). What sert lacks is here: an operation whose outcome is
  unknown (it never settled, or settled `unresolved`) has its return at infinity and takes
  whatever answer the model gives, so it applies at any point after its call, or never, as
  Porcupine treats an operation that timed out. Each object is judged alone (linearizability is
  local): the bank, the members, the counter. Which order is tried first is chosen so the right
  one usually comes first; it never changes the set of orders explored, so never a verdict: the
  operations that may be placed next are tried by their `hint` (the bank's: the first write of the
  guild's key whose ledger holds the move), else by their return (the idea of Lowe's just-in-time
  linearization: an answer comes right after the write that decided it), and one whose answer
  never changes the state (`observes` of the model: a refusal, a read) and fits now is placed at
  once, with no other tried in its place.
- **The narrowing** (`shrinkConflict`): the operations called after the return of the one no order
  could place go, then the answers of the others are let go by chunks (an operation let go still
  ran in its interval, with whatever answer the model gives there) while the history still fails
  at the same operation. Both cuts only widen the set of orders, so the answers left conflict in
  truth. **The timeline** (`drawTimeline`) draws them with the operations that ran alongside, and
  says in which states the answer was refused.
- **The history** (`readSharedCalls`) comes from the events the game already recorded: no event or
  field was added, and every history, the fingerprinted ones included, is byte for byte what it
  was. A call is the event that says the library accepted the operation, a return its
  `sharedEnd`, on the clock of the events' sequence numbers. What the keys hold at rest is a last
  read. The bank's ledger says which moves of unknown outcome applied, and the count how many
  hatches did (they commute and are never refused, so which ones does not matter): only the
  members keep operations whose outcome the search must choose.
- **The models**: `bankModel` (a withdrawal refused only when the bank holds less), `membersModel`
  (a join refused only when six are listed), `counterModel` (a hatch never refused).

On 10 seeds of each scenario the check finds no breach and decides each object in about as many
steps as it has operations (the first order tried is right). It bites: a mutant of
`modules/shared/pumpQueue.luau` that refuses at once, without a write, any operation never sent
that the value the server last saw refuses (a plausible saving of a write), was caught on 3 of 10
seeds of `sharedBank` and 4 of 10 of `sharedMembers` (a withdrawal refused while every order had
the coins, a join refused while the guild had room), where `checkShared` found nothing on any of
the 30 runs: a refusal that moves nothing leaves the settled state whole. `sharedCounter` cannot
show it, a hatch is never refused. A first mutant, a transform that writes nothing when every
operation of a call was refused, was never triggered: a server writes a key at most every 6
seconds and the read cache lasts at most 4, so these scenarios never run the transform on a cached
value. On the real service the path is reached, more seldom: a retry or a read of the key within
4 s of the server's next write.

`sharedBankCached` reaches it. The fake's cache takes a range per store (`world.cache.stores`, one
draw per cached value as before, so a run that sets none is unchanged), and the scenario keeps the
guild's key 6 to 12 s, past the time between two writes of a server: its next write often runs the
transform on the value its last one left, while another server wrote since. A withdrawal refused
on that stale value must not end the call: the transform writes the writer's log, the commit is
conditional, and the service runs it again on the current value. The mutant
(`modules/shared/sharedTransform.luau`, `wrote = true` made `wrote = wrote or refusal == nil`, so
a writer whose operations were all refused writes nothing and `UpdateAsync` cancels on the stale
refusal) breaches P6 on 6 of seeds 1 to 10 (2 with a withdrawal refused while every order had the
coins, 4 whose answers no order could be found for within the search's budget), and on none of
seeds 1 to 5 of `sharedBank`. Without the mutant, seeds 1 to 20 pass. The scenario has one
deposit for two withdrawals, so the bank runs low and refusals are common, and a tenth of the
writes fail instead of a quarter: with a quarter, the overlapping answers of a bank near empty
made seed 2 of the clean code a search with no verdict.

The 40-seed sweep of GitHub run 48810386790 found four more clean seeds with no verdict (23, 26,
34 and 36: "no verdict after 2000001 steps"). Not a defect: the histories admit an order. Seeds 23
and 26 replay the same here and were decided outside the bench by an exhaustive search that keeps
every set of operations left to place (460 s for seed 23), and seed 18 of a local sweep by a
search ordered by the guild's writes. Three things held the search back, and each was changed:

- *The order of the calls.* A server whose writes fail for a while leaves thirty operations open
  together, answered late and at once, and every early placement of each was explored before the
  right one. In the order of the answers seed 23 takes 4,164 steps and seed 26 789.
- *A refusal tried at its return.* A refusal answered after the bank had filled again fits only
  where the bank was low; tried at its return, it sent the search back through every placement
  before it (seed 18 of a local sweep: 3,168,281 steps in the order of the answers). An operation
  whose answer never changes the state now goes in as soon as its answer fits. It has to be a
  fact of the answer, not of the state: a join of a player already listed changes nothing now and
  lists the player after a leave, and a first version that placed whatever changed nothing now
  refused `sharedMembers` on every seed.
- *A batch answered long after it applied.* A write that lands while its call raises is answered
  when it is sent again, by its writer's log, 60 s later on seed 18: a dozen moves placed 800
  events too late. The search of the bank now tries each move first where the first write whose
  ledger holds it stands. That reads the stored value to order the search only; an order is
  still accepted on the answers and the times alone.

`checkLinearizable.spec` keeps a history of each of the first two shapes, undecided within 20,000
steps before and decided in a few hundred now, one that an early placement of an operation of
unknown outcome would refuse, and checks that a hint changes no verdict.

The same sweep could not be replayed seed by seed: seeds 34 and 36 passed when run alone. A
sweep worker runs many seeds in one process, and the writer ids of the shared mode came from one
count for the whole process (`newWriterId`), so the ids, the JSON of the guild's key and its
timing depended on the seeds the worker ran before. The count is now kept per job id: one count
per server on the platform, as before, and the same ids for a seed whatever ran before it.

The mutant above is still caught, by the new search too: on seeds 1 to 10 it breaches P6 on 6
(seeds 4, 5, 7, 8, 9 and 10: 5 answers no order gives, 1 with no verdict, a history that admits no
order being searched to its end).

**Limits.** A history that admits an order is cheap; one that admits none must be searched to the
end, and a window where 30 operations overlap (writes failing for a minute delay the answers by up
to 50 s) makes that search exponential: one mutant run (seed 1 of `sharedMembers`) gave no verdict
in its budget of 2,000,000 steps (9 s) and is reported as a breach of its own (P6, "could not be
judged"), not as a pass. The models are the test game's rules: a game whose guild refuses for
another reason needs its own model. The check is black box: it never reads the key's log of
writers, so it judges what a player was told, not how the module decided it.

### 4. Faults that vary from one run to the next (swarm testing)

**sert.** With `swarm` (on by default under `vopr`), each trial draws, for each of its 18 fault
kinds, a rate among four levels, the first of them 0 (weights 55, 25, 14, 6). One trial has no
dropped message and many stale reads, the next the reverse, so a fault that hides another does
not hide it in every trial.

**The bench.** Each story sets its own faults, most at fixed rates, some drawn per seed
(`tradeSoup`, `decisionStoreDown`, the budget stories, `troubleStores`). Rates vary; which kinds
are on does not: no seed of `soup` runs without its errors.

**Verdict: worth it, small, on the soups only.** A story aims at a window and keeps its faults. A
soup is where swarm testing pays: new scenarios `soupSwarm` and `tradeSoupSwarm` that draw, per
seed and per fault kind (error, committed error, delay, freeze, crash, cache lifetime, message
loss), off or one of three levels. New scenarios, so the fingerprints of the existing runs stay.

**Built.** `soupSwarm` and `tradeSoupSwarm` draw, before the story, a level per kind among ten:
error, committed error, late commit, delay, a transform run again, freeze, crash, the floor of the
cache's lifetime, message loss and clock jumps, with sert's weights 55, 25, 14 and 6 for off, low,
mid and high (`drawSwarm`, the knobs in `bench/scenarios/SwarmFormat.luau`, none of them
measured). The levels are recorded in the history as a `swarm` event. The soups' bodies are shared
(`runSoup`, `runTradeSoup`): `soup` and `tradeSoup` run them with their own fixed shares and
draw what they drew before (the fingerprints, and `tradeSoup` seeds 1 to 3 compared step for
step). Message loss does nothing to a trade on the core, which uses no MessagingService (P5).

### 5. Faults and services the bench lacks

| sert | What it does | The bench |
|---|---|---|
| `before` | the call fails, nothing written | `error` |
| `after` | the write lands, the call fails | `committedError` |
| `late` | the call fails with a timeout, the write lands later (twice the latency, at least 0.25 s), while the caller goes on | **missing.** A late landing exists only where a story holds a call on its way (`lateRedelivery`) or freezes a server. TLA+ models it ("raise and land later") and found hole 3 with it (`Session_NoRevisionGuard`); its limits ask for a bench mutant of each broken variant. **Built: `lateCommit`**, see below. |
| `retransform` | the transform runs once more, on the same value, before the run that counts | in effect: a transform runs again whenever the key moved since its value, and its first run is often on a cached value. Transforms are pure by contract. **Built: `rerunTransform`**, on in the swarm soups. |
| `stale` | in the code, MemoryStore reads only; DataStore staleness is its 4 s cache | the cache, 0 to 4 s, measured. Nothing to take. |
| `drift` | a server's clock jumps by up to 30 s at a request | clocks with their own rate and offset, never a jump. Kura measures durations on `os.clock`; the two uses of `os.time` in `src/core` are what a jump could touch. **Built: `server.jumpClock`**, on in the swarm soups; what a jump can touch is under [The model](#the-model), "Clocks". |
| `budget` | a request throttled at random | measured budgets, the queue of 30, the experience budget; a throttle at random is an `error` rule. Nothing to take. |
| `evict`, `drop`, `duplicate`, `subscribe` | MemoryStore and MessagingService | Kura version 1 uses neither (P5). |

The teleport race and the duplicated receipt of sert are in the bench already (`changeOfServer`,
the teleport of E9, `receiptReplay`). OrderedDataStore and MemoryStore stay out: Kura's budget port
knows only `GetAsync`, `SetIncrementAsync` and `UpdateAsync`, and no guarantee rests on another
service. The known limit stays true and costs nothing until a module uses one.

**Built: `lateCommit`.** A write hit by it raises for its caller after the round trip, as an
`error` does, while the write stays on a thread of the service and lands 0.25 to 20 seconds after
it reached the service (`Faults.lateness`, drawn from the stream of the faults; sert's lands at
least 0.25 s and twice the latency later, ours reaches past a retry and a renewal). A crash or a
freeze of the server does not stop it. An `UpdateAsync` that finds the key moved when it lands runs
its transform again on what the key holds then, as the TLA+ platform's "raise and land later"
does. The story `lateOldSave` (E2) gives one save of each of three players this fault, so the
retry and the next renewals of the session land first and the old save after them, then the
players change server. **The mutant of `Session_NoRevisionGuard`** removes the revision check of
`saveTransform` (the row "mine, `lastSession.revision >= this revision`", design 6.2): with it,
`lateOldSave` breaches on seeds 1 to 6 of 6 on `kura` (P4, 4 to 11 actions lost, and T1, T2, T3,
T5 from what the old data put back), while `releaseWrittenButErrored`, `repeatedSaveFailures`,
`soup` and `changeOfServer` (seeds 1 and 2 each), which only have errors that land before the
retry, pass with it. Without the mutant, `lateOldSave` passes. The conformance case
`lateCommitLandsLater` holds the fake to it; it needs `faults`, so it runs on the fake only.

### 6. Running each model against the other

Running sert's DataStore under our conformance harness means running third-party code, which this
repository does not do. Reading gives most of the answer with no risk. Every difference found is a
point where sert departs from what the real service did in our runs:

- **`UpdateAsync` is one step.** It waits its latency, then reads and writes the backing store at
  once: the transform never sees the server's cached value and two calls never race. The real
  service gives the first run the cached value and commits only if the key did not move (Q8,
  `staleCacheCommit`); the bench does the same.
- **A transform that throws makes `UpdateAsync` raise**, and one that yields raises "cannot yield".
  The real service cancels without an error (Q4, `transformErrorDoesNotWrite`).
- **The cache keeps a value 4 s.** Measured: a lifetime between 0 and 4 s, which the bench draws.
- **`ListVersionsAsync` lists one version per write.** Run 1 listed one version after three writes
  in one hour (Q6).
- **No budget by default** (`datastoreBudget` unset), else one rate per bucket with no queue.
  Measured: 120 at the start, 60 a minute for a server with no player, a queue of 30.
- **sert refuses more than 4 user ids (error 106) and metadata over 300 bytes.** Kura carries user
  ids and metadata through its writes (`carryKeyInfo`), so these became two conformance cases,
  `userIdsPerKey` and `metadataSizePerKey`, and run gh-48784768877 measured them (see
  [User ids and metadata per key](#user-ids-and-metadata-per-key)). sert was right on 4 user ids
  and wrong on the error: the service raises 512 (`UserID size exceeds limit of 4`), not 106. It
  was right on bytes where the documentation says characters: the documentation gives "300
  characters in all", the service's own error says `exceeds 300 bytes limit`, and a two byte
  character counts twice. The fake now enforces both, with the service's texts. Credit for the
  hint: sert's model, only read.

**Verdict: do not run it.** The reading above is the comparison; its last point became two
conformance cases.

### What to do, in order

| Rank | What | Cost | What it gives |
|---|---|---|---|
| 1 | A fault kind `lateCommit` in `createFaults`: the caller gets the error, the write lands later on the service thread. Added to the soups and to the session stories; a mutant that removes the revision check | half a day, about 50 lines and a spec; the sweep in the background on pc2 | the "raise and land later" of the TLA+ platform in every sweep, and the bench mutant `Session_NoRevisionGuard` lacks. **Built**, in `lateOldSave` and the swarm soups rather than in the existing stories, whose seeded runs must not change |
| 2 | The exploration prototype below, on `transactionInterleaved` | a day, about 150 lines | whether enumeration beats forty seeds on scripted stories, measured. **Done**: it pays a little (see [Exploring](#exploring-a-storys-draws-and-shrinking)) |
| 3 | If 2 pays: every story that draws from the scenario stream, and an `explore` tier of the background sweep | a day, then pc2 time | every injection point of every story played, not about half. **Built**: `explore` takes any scenario of either bench, and with no scenario explores them all; the tier is listed, not yet run |
| 4 | Shrinking, on the tape of 2 | a day after 2 | the draws that matter in a failure, and a replay token. **Done** |
| 5 | `soupSwarm`, `tradeSoupSwarm` | half a day | fault combinations no story aims at. **Built** |
| 6 | Conformance cases for 4 user ids and 300 bytes of metadata | **measured** by run gh-48784768877 (`userIdsPerKey`, `metadataSizePerKey`) and enforced by the fake | two limits of the fake added, with the service's error texts |
| 7 | Linearizability of the shared mode's answers, with operations of unknown outcome. **Built** (`checkSharedAnswers`, point 3) | two days | each answer of `sharedBank`, `sharedCounter` and `sharedMembers` judged, not only the settled state |
| 8 | A transform run again on the same value; a server clock that jumps | an hour each | little: transforms are pure by contract, and durations use `os.clock`. **Built**, both on in the swarm soups |

Not done: MemoryStore, OrderedDataStore, and running sert.

### The smallest prototype of point 1

`lune run bench -- explore transactionInterleaved [--seed n]`:

- `createTapePrng(chooser)`, a `Prng` for the scenario stream alone: `integer(a, b)` with at most 8
  values is a choice of that width and `chance` a choice of two; `range`, a wider `integer` and
  `next` return the middle of their range. The tree is then the injection, the write and the
  target. The seven other streams stay seeded.
- `exploreScenario`, the depth-first loop over a list of choices (prefix, values, widths), bounded
  by `maxRuns`.
- Measured: (a) the number of runs (56 expected) and their wall time on PC1, or on pc2 past ten
  minutes; (b) which of the 42 cases seeds 1 to 40 actually meet, from the scenario stream alone;
  (c) with `lune run mutate`, the 7 mutants of the story's patterns (`CommitBeforeAllPrepared` 2,
  `LiftWithoutAbort` 5): how many each method kills with this scenario alone, and after how many
  runs; (d) the cases where the injection never fires (a write the trade never reaches), which a
  sweep cannot show.
- It pays if it kills a mutant the forty seeds miss, or the same ones in fewer runs. If not, the
  sweep is enough for scripted stories, and what remains of the tape is shrinking (point 2).
- **Built and measured**: [Exploring a story's draws, and shrinking](#exploring-a-storys-draws-and-shrinking).
  The story with 42 distinct cases is the one of the transactions module (`lune run transactions
  -- explore`); the bench's own `transactionInterleaved`, on `kura`, has 24 combinations.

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
`os.clock`, `RunService.Heartbeat`, `HttpService` (GUIDs from the seed, JSON with buffers written as Roblox writes them), `BindToClose`,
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
Second 0 of a run is a UTC hour boundary. A scenario can make the wall clock of a server jump at
an instant, forward or back (`server.jumpClock(seconds)`, recorded as `clockJump`; an idea of
sert's `drift`); `os.clock` does not move. The swarm soups use it.

What a jump can touch in Kura. `src/core` reads `os.time` in two places. The first is the clock
of the memory stores (`serverShareOf`), which only a Studio without data store access uses: it
stamps their key info, and a jump there moves those stamps and nothing else. The second is
`clocks.time` of `createRobloxServices`, the bench's `server.clock.time`, read by:

- `elapsedSince`, the second measure of every duration of the lease. The holder takes the larger
  of its `os.clock` and `os.time` durations, so a forward jump only ends its lease early (value
  stops moving until the next `Saved`) and a backward one is covered by `os.clock`; a taker takes
  the smaller, so a backward jump only makes it wait longer and a forward one is covered by
  `os.clock`. A jump can cost time, never P2 or P3.
- `restartSessions`: the second save before an announced restart is armed for `restartAt` minus
  `os.time`, so a jump moves it earlier or later; the save at the announcement and the close
  still hold E8.
- stamps that no rule compares: `savedAt` (`saveInfo`), the `since` of the holder in the record,
  the `at` of a quarantined copy and of a problem report, the date `meta.erased` holds.

**Data stores.** Behind the port of `bench/fakes/DataStoreTypes.luau`, which mirrors
`GlobalDataStore`: `GetAsync`, `SetAsync`, `UpdateAsync`, `RemoveAsync`, key info with `Version`,
`CreatedTime`, `UpdatedTime`.

- **Cache.** A value a server read or wrote is served to it again for a few seconds without a
  request, in no time and at no cost, and it can be stale: another server may have written the key
  since. `GetAsync` and the first run of an `UpdateAsync` transform both read it, as measured on
  the real service. Each cached value draws its lifetime from the seed between 0 and 4 seconds, so
  a sweep meets the stale read and the fresh one; a scenario changes the range through
  `world.cache.lifetime`, and a maximum of 0 turns the cache off.
- **The read without cache.** `GetAsync(key, options)` with `options.UseCache = false` (Roblox's
  `DataStoreGetOptions`) is not answered by the cache: it is a request, with its budget, its
  latency and its faults, and what it brings back replaces the cached value (an assumption: the
  real service was not measured on that last point). `server.getFresh(store, key)` is the short
  form an adapter gives a library that takes its services as ports, and
  `Instance.new("DataStoreGetOptions")` exists for a library that names the engine.
- `UpdateAsync` runs the transform on the cached value when there is one, on a read of the service
  otherwise, then sends a write that only commits if the key was not written since that value was
  read; otherwise the transform is run again on the service's value. Returning nil cancels. A
  transform that throws or yields cancels without an error. The user ids and the metadata of the
  key are replaced by what the transform returns, and cleared when it returns none. That the
  commit stays conditional after a stale cached read was measured on the real service: Q8.
- A value is copied when the call is made and again when it is read. What a real data store refuses
  or silently changes is refused: a number that is not finite, a function, a table with mixed keys
  or holes, a table that contains itself, a string that is not valid UTF-8 (the error run 1 read
  on the real service), a key name over 50 characters, a value over 4 MB. Every value the store
  refused is recorded in the history (`storeRefused`), for invariant E7.
- `Version` changes at every write. The versions a key lists are one per UTC hour: the last value
  written in each hour that saw a write.
- Budgets: per experience and per minute, reads 300 + 40 x players and writes 300 + 20 x players;
  a request over it fails. Per server, one budget per request type (`GetAsync`,
  `SetIncrementAsync`, `UpdateAsync`), each refilled at 60 + 40 x its players per minute, starting
  with two minutes of that rate (120 for a server with no player, measured) and holding three at
  most (a guess: 146 was seen); a request over it waits in a queue of 30, and the next one fails at
  once. A request draws when it is sent, the counters run gh-48810381598 saw fall (Q9), with the
  `GetAsync` and `UpdateAsync` counters drawn together as the one read bucket they are: a read
  from the cache draws nothing, a `GetAsync` draws a read, `SetAsync` and `RemoveAsync` a write
  (`SetIncrementAsync`), and an `UpdateAsync` a write, and a read too when its first run read the
  service rather than the cache, once, when its first write is sent, so nothing when it cancels
  and nothing more when its transform is run again.
- The documented 4 MB of writes a minute per key is kept as a figure (`keyBytesPerMinute`) and
  **not enforced**: unconfirmed, see Q3.
- Latency: a round trip of 0.05 to 0.3 s by default, drawn per call, changed by a scenario (1 to
  3 s for the slow data store). The request travels on a service thread and the answer on a thread
  of the server, so a frozen server's write still lands and its answer waits.
- Faults (`bench/fakes/createFaults.luau`): a rule hits the calls that match its operation,
  server, store and key, with a probability and a count. `error` fails the call before anything is
  written, `committedError` lets the write land and then fails the call, `lateCommit` fails the
  call after its round trip while the write is still on its way, on a thread of the service, and
  lands 0.25 to 20 seconds after it reached the service (`faults.lateness`), so it can land after
  a later write of the same server; an `UpdateAsync` that finds the key moved then runs its
  transform again on what the key holds. `delay` holds the call; `rerunTransform` runs an
  `UpdateAsync` transform once more, on a copy of the same value, before the run that counts, and
  drops that result. `failNext(op, key, "before" | "after" | "late")` is the short form a game
  test can use (requirement A8). Every hit is recorded in the history (a `delay` excepted, as
  before). A rule draws from the stream of the faults only when it matches a call, so a run with
  no rule of a new kind draws what it drew before the kind existed.

**MessagingService.** At most once, no order: each delivery is lost with a probability the
scenario sets, when either end is cut off, and, by default, when the subscriber is frozen at that
moment. Whether the real service still delivers to a server that resumes is not known, so one
scenario runs both ways.

**Players and the platform.** `bench/game/createPlatform.luau` knows where each real player is. It
tells a server when a player joins or leaves, or does not tell it: an *unnoticed* departure leaves
the old server serving the player until it is told (a lagging server, a server resuming from a
freeze). It also calls `ProcessReceipt` for every purchase until a server answers
`PurchaseGranted`, again at each join, and can miss an answer and ask again.

**Builds.** A server runs a build of the game (`bench/game/createBuild.luau`): a data version, the
migrations it knows, and two bugs a scenario can switch on (a validation that refuses every
record, earns that create coins nothing accounts for). `stage.server(name, options, build)` starts
a server on one, so a scenario can deploy, roll back or run two places apart.

**The tools machine.** What a library runs from outside the game servers (erasure, a refund, a
switch, a sweep) runs on a machine named `Tools`: it has its own handles on the
data stores, no game and no player. A scenario also uses it to leave in a key what another build or
a bug would (`stage.tamper`). Its writes are not held to P1; `checkTools` judges what they promise.

**The history.** Every committed write (with the value), every load, save result, release,
session end, game action, injected fault, refused value, tool run, crash, freeze and shutdown is
recorded with the true time. The invariants read nothing else, with one exception: whether a
holder was still serving at the instant its record was taken cannot be read afterwards, so the
run records it when it happens (`takenFromLive`, `bench/scenarios/watchTakeovers.luau`).

## The adapter interface

`bench/adapters/AdapterTypes.luau`. An adapter translates one library and adds no behaviour:

| Member | What it is |
|---|---|
| `capabilities` | What the library offers beyond sessions and receipts, by name: `transactions`, `transfers`, `schema`, `limits`, `teleport`, `restart` (it acts on an announced restart), `view` (it reads a record without a session), `worlds` (it holds a record that belongs to no player), and those of its tools (`erasure`, `refunds`, `orders`, `restore`, `repair`, `switches`, `naming`, `sweep`) |
| `boot(server, { build })` | Starts the library on one simulated server, with the build of the game, and returns the functions below |
| `load(userId, hooks)` | Loads a profile and takes the session; nil when it failed, was refused or the player left, with the reason of a refusal (`NewerData`, `MigrationFailed`, `Corrupt`) |
| `session.read()` | The data as it is in memory. The game only reads it |
| `session.apply(operation, args)` | Runs a named operation of `bench/game/gameOperations.luau` on the data, synchronously; false when it was refused and nothing changed |
| `session.isActive()` | Whether the library still lets value leave the session |
| `session.save()` | Saves now and answers `Saved`, `NotOwned`, `Failed` or `Unknown` |
| `session.release()` | Saves and releases; same answers |
| `hooks.onSave` | Every save the library finished, with what it says it stored |
| `hooks.onSessionLost` | The session ended without the game asking |
| `processReceipt(session, id, operation, args)` | Grants a purchase by a named operation, the way the library documents, and answers the platform |
| `transact(steps)` | Optional (`transactions`): named operations on several profiles as one, all or nothing |
| `send(session, target, transfer, args)` | Optional (`transfers`): a transfer of `gameTransfers` to another player's record or to a world record; true when accepted, the delivery being the library's business |
| `worlds.hold(worldId, hooks)` | Optional (`worlds`): loads a record of the world (a string id) on a server with no player, waiting for its lock as for a player; the hold adds to its counter through an operation (`tick`), and `hooks` hear each confirmed save and the end of the session (`released` or `lost`). On the core it is a second instance over the services of the server, with a store name of its own (`worlds`), made at the first hold (`createCoreWorlds`) |
| `tools` | Optional, each with its capability: `erase`, `refund`, `order`, `restore`, `repair`, `sweep`, run on the tools machine |
| `readStored(value)` | For the checker: the player data, the lock holder, the session counter and the `lastSession` of a stored value; the ids in transit in it (outbox, inbox, orders), a transaction it is prepared for, the migrations that ran on it, the slices the game does not declare, and whether the game can read its data |
| `world` | Optional: the store of the world records and how to read one, for a library that writes them itself |
| `tamper(value, change)` | For scenarios: the stored value with its player data changed |
| `view(userId)` | Optional (`view`): reads a player's record without a session and answers whether it exists, whether another server holds it and the game's data in it, or the library's refusal. `boot` may be given `viewReadsPerMinute` |

A named operation changes the data in place and returns true, or refuses, changes nothing and
returns false. An adapter whose library keeps a mutable table applies it to that table; one whose
data is immutable runs it on a copy and adopts the copy. A scenario lists the capabilities it
`needs`, and is reported "not applicable" on an adapter that lacks one.

Adapters today:

- `createProfileStoreAdapter`: ProfileStore 1.0.3 as patched by Scribe
  (`bench/reference/profilestore`, see `THIRD-PARTY.md`), used as its documentation says, with
  `SaveAwait` for receipts. Its one capability is `erasure`, through the `RemoveAsync` the
  library documents for it.
- `createNaiveAdapter`: `GetAsync`, `SetAsync` every 30 seconds, no lock, the template when a read
  fails. With `naive-transact` its two-write "transaction" is offered as a transaction. With
  `naive-modules` it also has transfers with no sequence number (the credit is written straight
  into the target's key and tried again when the call raises), and tools that write a
  key with no regard for its holder. Its only purpose is to show that the invariants of the modules bite.
- `createKuraAdapter` (`--adapter kura`): the core of this repository, session mode,
  through its public API; `docs/design.md`, section 12, says how each member maps. The game reads
  through the library's `read` and acts through `apply`: each operation of `gameOperations` is
  declared as an operation of the core, run on a copy the core adopts. A `beforeSave` collector
  that changes nothing notes the value each save takes, and `isActive` is the library's
  `canMoveValue`. Values handed out are frozen, the default of the core;
  `--adapter kura-unfrozen` turns that off ([values.md](values.md)). The slice carries the validation and the migrations of the build (capability
  `schema`); the read without the cache is the fake's own (`server.getFresh`). Its
  `processReceipt` is `receipts.processAsync` of `modules/receipts`, registered on the instance as
  a game registers it: the purchase id goes in the zone of the record with the grant, in one
  write. Its `send` is `inbox.send` of `modules/inbox` (capability `transfers`): a gift or a
  chest deposit is a debit and an outbox entry in one write, delivered once by sequence number.
  The chests are world records of the core, which `world` reads; no server of the test game holds
  one, so a deposit waits in the inbox of its chest and counts as in transit. `readStored` and
  `world.read` report what waits in the outbox, the inbox and the parked entries of a record. Its
  `teleport` is `teleportAsync` (capability `teleport`): the test game hands it the call to the
  platform, and a record the library loads again by itself, after a teleport that did not
  happen, reaches the game through the hooks `onReloading` and `onReloaded`. Its `transact` is
  `transactions.transact` of `modules/transactions` (capability `transactions`,
  `createCoreTransact`): the four steps of a trade are one transaction on the records of the
  server, with its decision keys in a store of their own (`createCoreDecisions`), and the game
  hears `done`, `abandoned` or `unresolved` once the `Pending` settles. Its `drops` are those of
  `modules/drops` (capability `drops`, `createCoreDrops`), on the same inbox as the
  transfers: a dropped item moves from `items` to `ground` in its owner's record and stays
  there, listed in the zone of the module, until a pick-up, a transfer from the dropper to the
  picker, takes it, or it comes back. The game thus moves no value by hand on this adapter.
  `readStored` reports the transaction a record is prepared for, so T6 is judged on the core. Its
  tools (`createCoreTools`) each start an instance of the build on the tools machine: the sweep of
  orphan transactions (capability `sweep`, `sweepCore`) on the decision keys it is handed, on the
  same ports as the trade scenarios (`sweepPortsOf`); `eraseAsync` (`erasure`); `orders.refundAsync`
  (`refunds`); orders, holds and lifts placed from that instance or through the order tool over
  Open Cloud on the simulated service (`orders`, `createSimCloud`), sent again with the same id
  after a failure; `restoreAsync` at the time of a version of the key (`restore`); and the repair
  of a corrupt record from its quarantined copy (`repair`). It has no
  limit of its own.
- `--adapter kura-renew20`, `kura-renew30` and `kura-renew60`: the core with the option `renewSeconds` at 20, 30 and 60 s, for the lease and renewal scenarios (see "The renewal period" below).
- Removed 03/12, owner, with the `unlocked` mode: `createKuraAdapter("unlocked")` (`--adapter kura-unlocked`), the same core in the
  `unlocked` mode (requirement C3), with no receipts module and no transfers, which that mode
  refuses. The game plays on whatever `canMoveValue` says, since the data holds no value the mode
  protects. The adapter declares in `states` what the mode keeps (E1, E2, S1 to S6): the sweep
  counts a breach of any other requirement apart, in the column of violations as "outside the
  mode", and fails only on a breach of a stated one (`isStated`). Ownership and value (P1, P2,
  T1, I1) are broken by design there, and coins are destroyed when two servers change one record
  and the last write of the slice wins: that is the mode, and the reason it is for settings. The
  mode writes the slice only with a save that carries a change of it, so the adapter reports the
  snapshot of such a save only (`claimed`); another save claims nothing of the slice, which it
  does not store. E5 is not stated: its checker (`checkTemplateOverwrite`) judges a load by what
  the key held at its `loaded` event, not at its read, and in a mode with no lock an old server may
  commit between the two (seed 11 of `unnoticedDeparture`: read at 177.1 s, the old server's
  commit at 177.3 s, `loaded` at 177.4 s). C3 claims E5 again once a checker compares with the key
  at the read for a library with no lock in the key.
  **40 seeds**, `--jobs 4` (2026-12-01, after the second review): no breach of a stated
  requirement in any scenario (426 s). E5 still counts outside the mode in 8 runs
  (`unnoticedDeparture`, `lostReleaseMessage`, `receiptReplay`, `shutdownDuringPurchase` one
  each, `massDepartures` and `soup` two each). A first sweep of the same commit before the
  adapter claimed only what a save carries counted E1 in 37 scenarios, every time on a save that
  stored nothing of the slice (the first save of a visit with no change, at 10 s): the adapter
  claimed the whole session's value, not the mode's write.
  The session mode on the same commit (40 seeds, `--jobs 4`, 502 s): 31 scenarios with no
  violation, T1 and I1 only in the 9 known scenarios and on the same seeds as before this review.

The receipt scenarios (`receiptReplay`, `receiptGrantImpossible`, `shutdownDuringPurchase`) thus
run the receipts module on the core. The module is also held to T5 and E2 by seeded stories in
its specs (`runReceiptStory`), on the core over the memory world of `src/testing`: two servers,
answers the platform misses, saves that fail or land and raise, changes of server with a
release, with a takeover and without the old server noticing, and shutdowns.

**The core with its transfers, 40 seeds** (`lune run bench -- sweep --seeds 40 --adapter
kura`): 40 scenarios applicable, 10 not (they need transactions, refunds, switches, the
audit, erasure or naming). No violation of P1, P2, P3, P4, E1, E2, E4, E5, E6, T3, T4, T5, S or
I4: the transfer scenarios (`replayedDelivery`, `lateRedelivery`, `floodedInbox`) and every chest
deposit now run through `inbox.send`. T4 is held in a narrow sense there: no server of the test
game holds a chest on this adapter, so the credit of a deposit never runs, and T4 proves only that
the debit and its outbox entry are written together. A chest credited twice, and I1 for the items
in a chest, are tested by the world scenarios of `lune run transactions` (`worldChest`,
`worldChestSplit`, `groundDrop`, `groundDropSplit`: a server holds the world and credits it, see
[`transactions.md`](transactions.md#players-and-worlds)), not by this sweep. A shutdown with more
records than the budget can release, and a save that fails on one side of a trade, are there too
(`shutdownBudget<regions>x<players>`, `tradeSaveFails`, on servers that read their budget as on
Roblox; [`transactions.md`](transactions.md#a-short-shutdown-and-a-failed-save)). What is left is T1
and I1, in 9 scenarios that crash, freeze or cut off a server (`serverCrash`, `frozenServer`, `frozenServerBuffered`,
`renewalFailing`, `serverLosesDataStore`, the two outages, `receiptGrantImpossible`, `soup`),
and every case is a trade or a dropped item the test game still moves by hand on two keys, as
long as the core has no transaction: the measure of the game's exposure, not of the library's
writes.

**The core with its transactions and dropped items, 40 seeds** (2026-12-01, `--jobs 4`, 1450 s):
the trades go through `transactions.transact` and the dropped items through the drops module, so
the test game moves nothing by hand. 48 scenarios applicable, 8 not (refunds, switches, the
audit, erasure, naming, and `orphanTransaction`, which needs the sweep). Every T1 and I1 seed of
the paragraph above is gone, and T1 is breached nowhere. `sameItemTwoTrades` and `tradeSpam`,
now applicable, have no violation. Two things are left, both reported as breaches:

- **T6 in 26 scenarios**: at rest, a record is still prepared for a transaction (for example
  `shutdownFiftyPlayers`, 21 seeds of 40; `massDepartures`, 14; `serverCrash` seeds 12 13 17 21
  25). The module leaves a prepared record to its next owner, at its next load, or to the sweep
  (T6), and the rest of a run loads nothing again and runs no sweep: the adapter maps no tool
  yet. In the quick tier this is `changeOfServer` 2, `clockSkew` 3, `shutdownFiftyPlayers` 2 5,
  `ordinaryActionSpam` 3, `transactionInterleaved` 3, `failingMigration` 3 5.
- **T2 and I1 in 3 scenarios**, each on a player that also holds a T6: `transactionInterleaved`
  21 (I1), `shutdownFiftyPlayers` 25 (T2, a credit without its debit), `sliceRenamedDuringRollout`
  3 (T2) and 17 (T2, I1). Traced on `transactionInterleaved` 21: server A crashes at 76.6 s just
  after the decision of trade28 (item24, from 1002 to 1001) is written; 1001's record applied it
  and holds item24, 1002's still holds item24 with the transaction prepared, its steps
  `giftCredit` and `takeItem` not yet applied, and neither player loads again before rest. The
  stores at rest show one side of a committed transaction; the other side waits for the next
  load of its record. Whether the checker should count it as in transit, or the rest should
  sweep first, is left to a decision: the checks are unchanged.

`kura-unlocked` on the same commit (1170 s): no breach of a stated requirement; the
breaches outside the mode are those of the paragraph on that mode.

**With the rest pass, 40 seeds** (2026-12-01, `--jobs 4`): the core maps the sweep, every run
ends with the rest pass, and a release written still prepared after its own server decided is
a T2. T6 is gone from every scenario but `sliceRenamedDuringRollout` 3 and 17. What is left is
the library's, not the bench's:

- **T2, a release written still prepared**, in 25 scenarios, on exactly the seeds of the T6 above
  (`ordinaryActionSpam` 3, `restartAnnouncedSlowStore` 1 to 39, `shutdownFiftyPlayers` 15
  seeds...). Traced on `ordinaryActionSpam` 3, with no fault and a clean shutdown: trade531 is
  prepared on 1001 and 1003, the shutdown starts at 85.61 s, server A writes the decision
  `aborted` at 85.89 s, then writes the releases of 1001 (86.05 s) and 1003 (86.15 s) still
  holding `tx.pending` of that transaction: the abort decided during the release wait never
  reaches the release write, and the record waits for its next load. **Fixed** (2026-12-01): a
  decision that comes while a release waits for its reserved slices is put in memory, an abort
  asked or the steps of a commit applied (also on a closing server), and the release writes it
  (design 11.4, step 3). The quick tier with `--expected` now exits 0 on all four adapters
  (`kura` 107 s, `kura-unlocked` 67 s, `profilestore` 9 s, `naive-modules` 13 s, 4
  workers), and `ordinaryActionSpam` 3 has no violation. The 40-seed sweep was not run again.
- **T6, T2 and I1 on `sliceRenamedDuringRollout` 3 and 17**: the transaction prepared on the old
  build names the slice `game`, the migration `renameGame` of the new build moves the data to
  `progress`, and no load can apply its steps any more. Fixed by the moves of version 9 (design 30.13): a
  reservation under the old name holds on the slice that received it, so the committed steps
  apply there; seeds 3 and 17 replay with no violation (2026-12-01).

`kura-unlocked` (1346 s): no breach of a stated requirement; T1 now counts outside the
mode, where the last write of the slice wins.

**With the development checks of version 7** (2026-12-01, `--jobs 4`, 850 s): the bench runs the
core in the test world, so the double run, the replay check and yield detection are forced on in
every scenario (C4), with the default writing mode `copy`. The 40-seed sweep of `kura` gives
the same violations on the same seeds as without them (T1 and I1 in the 9 scenarios above, none
elsewhere) and no thread error: no operation of the test game or of the modules is impure, none
yields, and no replay at a save found a difference.
**The edges of a session, 40 seeds** (version 7: the renewal that reuses the stored form, the
teleport, the gate woken through the tasks port). The nineteen scenarios of the session protocol
were swept before and after the change of the renewal, on the same seeds: every figure is the
same, row for row. The stale window stays at 1.5 s at most in `frozenServer` (median 0.3 s), and
the most a crash loses at 19.1 s of play in `serverCrash` (median 9.5 s), under two renewal
periods. No violation of P1 to P4, E1 to E5 in any of them; T1 and I1 remain where the paragraph
above says.

| Scenario | Violations | Stale window max / median (s) | Data lost max (s) | Slowest load (s) | Measure |
|---|---|---|---|---|---|
| `fullServerRenewals` | none | 0.0 / 0.0 | 0.0 | - | 26.3 % of the experience's writes, 16.6 % of the server's `UpdateAsync` budget, 0 throttled |
| `teleportSaved` | none | 0.1 / 0.1 | 0.0 | 0.6 | 624 loads, none waited |
| `teleportSaveFailed` | none | 0.1 / 0.1 | 0.0 | 0.6 | |
| `teleportSaveUnknown` | none | 1.4 / 1.2 | 0.0 | 0.6 | 83 writes landed while their call raised |
| `teleportInitFailed` | none | 0.1 / 0.1 | 0.0 | 0.6 | |

The stale window of `teleportSaveUnknown` is the time between a release that landed behind an
error and the write that finds it: the profile is read-only and value cannot move all along,
so nothing is served from it. A full sweep of every scenario was not run again: the other
scenarios do not go through the code that changed.

## The test game

`bench/game`. On each server, a player with a live session acts every one to three seconds:

- **earn** coins, and sometimes mint a unique item (ids are never reused);
- **gift** coins to another player;
- **trade**: buy the first item of another player of the same server for coins;
- **drop** an item on the ground of the server, **pick up** one lying there;
- **deposit** an item or coins into a world chest, a key no player owns;
- **buy** a product, which the platform turns into `ProcessReceipt` calls.

Two more actions are only asked for by scenarios: **mint** an item now, and write a **note**, free
text of the size and the bytes the scenario gives.

Every change goes through a named operation (`earn`, `giftDebit`, `giftCredit`, `takeItem`,
`addItem`, `dropMark`, `dropRestore`, `takeDropped`, `depositDebit`, `grantPurchase`,
`refundPurchase`, `writeNote`, and one per migration), and value moves by the best means the
library has:

| Move | With `transfers` | With `transactions` only | Otherwise |
|---|---|---|---|
| gift | `send` to the player, wherever they are | `transact`, same server | two changes in memory, same server |
| deposit | `send` to the world record | by hand | the profile is debited in memory, then the game writes the chest with `UpdateAsync` |
| trade | `transact` (when the library has it) | `transact` | four changes in memory |
| drop, pick-up | with `drops`: the item stays in the dropper's record (`ground`) and the pick-up is a transfer from the dropper to the picker | by hand | the item leaves the profile for the memory of the server, and enters the picker's in memory |

On the core in the session mode (`kura`) every row takes the first column: the game moves
no value by hand there, so a breach of T1 to T4 or I1 on it is a defect of the library, not of
the game. The baselines keep the moves by hand, which is what the bench measures of them.

The game is written as a careful game on top of a profile library would be: state keyed by user id
and never by the Player object, one visit per player at a time, `isActive()` checked before value
leaves a profile, the player sent away when the session is lost. On a library without the
capability `schema` it also does by hand, after each load, what such a game would
(`prepareByHand`): it refuses data it cannot read, refuses a record on which a migration its build
does not know ran, and runs its own migrations in place. Transfers are kept by id on both sides, so
the checker can find, or not, each side in the stored data; a credit applied twice shows as twice
the amount.

## The invariants

`bench/invariants`, all checked on the recorded history after the run.

**The rest pass and the settled state.** Every run is brought to `rest` the same way
(`runScenario`), and every check judges the run as it stands there. An adapter with the capability
`sweep` then goes through a rest pass (`restPass`): every player comes back once to a fresh
server of the newest build, which loads the record and releases it at once (a short session), and
the sweep tool runs on the decision keys left. A load resolves a record prepared for a
transaction, the sweep clears a decision key nobody acknowledged, as at the end of the trade
scenarios (`restTrades`). Only T6 and the conservation of value (T1 to T4, I1) judge the settled
state after the pass (`Facts.settled`); the other checks never see its writes, and the records
it resolved stay counted (`preparedAtRest`).

| Id | Invariant | How it is checked |
|---|---|---|
| P1 | Only the holder writes owned data | Every write that changes a profile's data comes from the server holding the record in the version it replaced (or loading a record nobody holds). The session counter of a key never goes down. A lock is never taken outside a load |
| P2 | No value leaves through a server that no longer holds the record, or whose save failed | Every gift, trade, drop or deposit happens while the acting server is the holder, and while the last save its library reported for that session is not `Failed`, `Unknown` or `NotOwned` (value cannot move). Measure: the **stale-serving window**, the seconds a superseded session stays served, frozen time not counted |
| P3 | A record is never taken from a live holder | No write of another server moves the lock away from a server that runs and whose game still lets value leave that profile, judged at the instant of the write |
| P4 | A player gets a session or a refusal, and finds everything | Every arrival ends in a load, a failed load or a kick. In a scenario marked `lossless` (a change of server, a game update), any progress lost is a breach. Measures: load time, failed loads |
| T1 to T4 | Value is conserved across transfers | Once the run is settled (below), a credit is durable only with its debit, and once: gifts and trades (T1 by hand, T2 through a transaction, T3 through a transfer), chest deposits (T4). A debit durable without its credit is value destroyed, unless the transfer still waits in an outbox or an inbox, or is parked there (refused by its credit for good, kept for a tool): it is then **in transit**, counted apart. Destroyed value is a breach where the library carried the move (T2, T3, a deposit it sent). A transaction reported abandoned must leave nothing behind. A unique item a record held that is in no container is destroyed (T1); a drop excuses it only on a library that keeps dropped items in server memory, not on one with `drops` |
| T6 | Nothing stays hanging | Once the run is settled, no record is still prepared for a transaction and no decision key is left. Measure: the records prepared at rest, before the rest pass (`preparedAtRest`). A release written still prepared for a transaction its own server had already decided breaches T2. A refund a tool reported done is in the profile exactly once, or still waits in the record |
| I1 | A unique item is in one place | At rest, no item id is in two containers. Items in none are counted as lost, and breach T1 once a record held them |
| E1 | Saved means on the key | Every save reported `Saved` matches a write of exactly that data by that server, or of that data in an older pair of versions its build can write, through the ways back of its steps (`olderPairs`: a build that writes in two steps, S3). Measures: writes that landed while the call raised, whether the library later recognised them (it needs `lastSession` in the record), releases that landed but were not reported saved |
| E2, T5 | Nothing granted twice, no purchase lost | Every receipt answered `PurchaseGranted` is in the stored profile, once |
| E4 | Closing saves everything it can | BindToClose never returns while a release is in flight. Measures: shutdown time, servers killed at 30 s |
| E5 | A failed load destroys nothing | A session that loaded less than the key held never writes the key |
| A1, E6 | An ordinary action is free | A run of earns bracketed by a scenario neither moves the clock (it never yields) nor sends a data store request. A burst of actions that write at once leaves at least one request in the budgets of the server |
| E7 | A record does not grow until it breaks | The data store never refuses a value of the profile store (too large, or not valid UTF-8) |
| E8 | An announced restart saves every record and closes nothing | A server told of its restart writes every record it holds by a call made within `RESTART_CALL_SECONDS` (3.5 s) of the announcement that lands within `RESTART_SAVE_SECONDS` (8 s), and again the same way `RESTART_SAVE_LEAD_SECONDS` (10 s) before the announced time (a save in flight at the announcement does not count: the fake records when each write was called; the save that waits for it is judged from its landing instead, since a call that met another write runs its transform again and takes longer than one latency, `checkRestart.spec`, 2026-12-03); a record held at the announcement whose player stayed is still held at that second save. A save is not judged once the server closes or loses the record. The close with no BindToClose that requirement E8 names is `serverCrash` in effect: no scenario of that name |
| E9 | A teleported player is sent only once released, and finds a session | The call to TeleportService comes while the source no longer holds the record, and never in a teleport the library answered as cancelled. The destination loads within 5 s (the record was free). A player who was not sent after all (the call raised, `TeleportInitFailed`) gets a session on the source again within 60 s. What the player had is judged by the loss measure (`checkTeleports`) |
| E10 | The renewals of a full server stay within their share of the write budget | In a span a scenario brackets (`budgetStart`, `budgetEnd`), the writes of the server to any key, a profile or another record of a player, of what the experience may write with that many players, no request of the server meets a throttle code (the fake records them), and every record is still held at the end. Measures: the share of the experience's writes and of the server's own budget (`checkRenewalBudget`) |
| E3 | The library never takes the share of the request budget the game keeps | In a span a scenario brackets (`reserveStart` with the players of the server and the reserve, `reserveEnd`), the writes of the server to the profile keys in any minute fit in 20 a minute for each player less the reserve (with the writes of two more seconds: a commit is seen when it lands, a write is counted when it leaves), no request of the server meets a throttle code, and every record is still held at the end (`checkBudgetReserve`). |
| A17 | A view never writes, never shows a state that was never saved, never delays a load | Around each view the scenario records `viewStart` and `view` (the answer, whether the record exists and is held, the data shown). A record some server viewed and none ever started to load is never written. A view answered `ok` shows a state the key held, with the same data and the same mark (no record, a holder, no holder), at some instant between `VIEW_STALE_SECONDS` (45 s: a renewal period, the cache window and the 30 s a view is kept) before it was asked and its answer. On a server whose library views, no `GetAsync` request waits in the queue of the server's budget (the fake records each wait as `queued`): views stop at the floor the loads need (`checkViews`) |
| P6 | A shared value applies each operation once, and value moves with a record whole | `checkShared`, on the settled state. The guild keeps a ledger by move id: a deposit holds there what left the record and did not come back (`sent - received`), a withdrawal minus what the record was given; a move whose intent still waits in its record may hold nothing yet. Every ledger entry is a move of some record, the bank is the sum of its ledger and never negative. A record is a member exactly when the guild lists it, unless one of its joins or leaves still waits. The counter holds every addition that settled `done`, and no more than were accepted and not refused. |
| P6 | Each answer of a shared value is one a single copy of it could give | `checkSharedAnswers`, on every answer. From the same events, each operation is called when the library accepted it and returns when it settled, on the clock of the events' sequence numbers; the write that decides it lands in between. There must be one order of the operations, consistent with real time, in which a sequential model gives every answer (`bankModel`: a withdrawal refused only when the bank holds less; `membersModel`: a join refused only when six are listed; `counterModel`: a hatch never refused) and ends on what the keys hold at rest, read as a last operation. An operation that never settled, or settled `unresolved`, may have applied at any point after its call, or never; the bank's ledger says which moves of unknown outcome applied, the count how many hatches did. The search is that of Wing and Gong with Lowe's memo (`bench/libraries/checkLinearizable`, credited to sert and Porcupine under [Reuse of sert's simulation](#reuse-of-serts-simulation-ideas-weighed-and-built), point 3); a breach names the answer no order gives, the states the model was in when it was refused, and a timeline of the few operations that already conflict. A withdrawal refused while every possible order had the coins leaves the settled state whole: only this check sees it |
| T4 | A record that belongs to no player keeps what was confirmed, and one server holds it at a time | `checkWorlds`, from the events of `worldRecord` (`worldLoad`, `worldTick`, `worldSaved`, `worldEnded`, `worldClose`): a load gives at least every counter a save confirmed before it (E3), no more than a holder reached, and after a confirmed release the very counter its holder last had; no operation is accepted on a server once another loaded the world (P1); every shutdown of a holder finishes within the close budget (E4); the last load of the story succeeds |
| A20 | A time away comes from the service's stamps, never from a server's clock | On the scenarios that record `awayWatch`, each `loaded` event carries what the library told the session (`awaySeconds`, `loaded`, `lastOwnerWrite`, capability `awayTime`). From the commits alone: the acquiring write is the last commit at or before `loaded`, and the last owner write the last commit before it that changed `lastSession`. A time away is never under the gap between their stamps, never over it by more than `AWAY_OVER_SECONDS` (a renewal period), and absent only when the session before never wrote as owner. The servers of the scenario read clocks an hour apart, so a duration from a server's clock breaks the rules by an hour (`checkAwayTimes`) |
| S1 | Unknown slices are kept | Once a key holds a slice the game does not declare, every later write of a game server still holds it |
| S2, S3, I4 | A refused load changes nothing | After a load refused with `MigrationFailed`, `NewerData` or `Corrupt`, no write of that server changes the player data of the key. No server writes over a record migrated by a build it does not know (S3). No session is opened on data the game cannot read, and such data is never replaced (I4) |
| S3 | A two-step deployment never makes a record unreadable to the build its switch stands for | From the tools `rollOut` and `rollBack` (capability `twoStep`) and the pair of versions each write stored the game's data in (`StoredProfile.pair`): once a pair is switched on, no load is refused with `NewerData` until a newer pair is; no game server writes a pair above the newest one switched on (a higher serializer version or migration version), except within `ROLLOUT_BOUND_SECONDS` (60 s, a poll of the switches and more) of a rollback that took the newest pair off (`checkTwoStep`). A write that leaves the record's pair and data as the write before it left them stores no pair: the lock write of a load never changes the data (design 6.1). That a record a build refused stays as it was is the row above |
| X5 | Erased means erased | A session opened before an erasure never writes the player's data again. What an erased player owned is neither lost data nor a broken transfer |
| N1, N5 | Names | A player's key reads back as that player. No session is opened under a new data version without a stated reset |
| N8 | The list of a player's records is right | removed 03/12, owner |
| - | Data lost | Progress the real player saw and that the next load, or the final state, does not have, in actions and in seconds of play |
| CHECK | The run itself | No thread threw; every stored profile adds up from its own records |

The ground truth for "who holds the record" is the lock in the key when the library keeps one
there, and otherwise the last server that loaded the profile.

The specs prove that the checks bite. In `bench/invariants/checkHistory.spec.luau` the naive
adapter is caught on P1, P2, P4, T1, I1, I4, S1, S2, E4, E5, E7, T5, on T2 with its two-write
transaction, and on T3, T6, X5, N4 and N5 with its modules; ProfileStore is caught on P2,
P3 and E6. The rules no adapter of the bench breaks by itself (A1, S3, E9, E10, a record left
prepared, value in transit) have a spec next to their check that hands it the exact history
(`bench/spec/checkSynthetic.luau`), as do the answers of the shared mode (`checkSharedAnswers`), which the core
gives right: a mutant of the shared mode that breaks them is described under
[Reuse of sert's simulation](#reuse-of-serts-simulation-ideas-weighed-and-built), point 3.

## The scenarios

`bench/scenarios/stories`, one file each. Every scenario takes a seed, which sets its timings as
well as the interleaving. After the script, every run is brought to rest the same way: frozen
servers never come back, running servers shut down, and the final state is judged. Every invariant
is checked on every run; "For" names the requirements a story was written for, and "Needs" the
capabilities without which it is not run.

| Scenario | For | Needs | Story |
|---|---|---|---|
| `changeOfServer` | P4 |  | Players hop between three servers (teleports), arriving up to five seconds after they left. |
| `rapidRejoinSameServer` | P4 |  | A player leaves and rejoins the same server within two seconds, five times over. |
| `quickRejoinEveryStep` | P4, P1, E9 | teleport | With every data store call taking up to a second and a half, players leave and rejoin the same server at once while a load, a release or a teleport that fails in every way is at any of its steps. |
| `rejoinOldPlayerReferenced` | P4 |  | A player rejoins the same server before it handled the departure of the previous Player object, which is still referenced: two visits of one user overlap. |
| `releaseWrittenButErrored` | P4, E1 |  | A player leaves; the write that releases the record lands, but the call raises. The player joins another server at once. |
| `gameUpdate` | P4 |  | A game update: the two servers of the old build shut down one after the other, and their players reconnect within seconds to servers of the new build. |
| `serverCrash` | E3, P4 |  | A server crashes mid-play; its players come back on another server. |
| `frozenServer` | P1, P2, P3 |  | A server freezes, its players move on, then it resumes with all its threads. Messages sent to it while frozen are lost. |
| `frozenServerBuffered` | P1, P2, P3 |  | The frozen server again, but MessagingService delivers what was sent to it when it resumes. |
| `unnoticedDeparture` | P2, P4 |  | A player joins another server while the old one has not noticed the departure. Messaging works and clocks agree: the control for the next three. |
| `lostReleaseMessage` | P2, P3, P4 |  | The same departure, but every message between servers is lost: the old server only learns from the key. |
| `clockSkew` | P3 |  | The same departure with working messages, but the wall clocks of the two servers are each off by up to 10 minutes, and their rates by up to 1 percent. |
| `renewalFailing` | P3 |  | A holder that is alive and serving cannot write, so its sign of life stops; one of its players joins another server without the holder noticing. It must not be taken from while it still lets value leave. |
| `renewalPeriodMixed` | P3, P2, P1 |  | A game update changes the renewal period (`renewSeconds`): servers of 10 s and of 30 s run side by side, and each freezes in turn while a player of it joins the other one, then resumes within the lease of 30 s. Neither may be taken from while it still lets value leave: a taker waits the lease the holder wrote in the record. |
| `stolenReleasedThenOldWrites` | P1 |  | The record is taken from a holder that does not know it, the taker releases it, and only then does the old holder save: an absent lock is not its own. |
| `lateOldSave` | E2, E1, P4 |  | One save of each of three players raises while its write is still on its way (`lateCommit`) and lands 3 to 25 seconds later, after the retry and the next renewals of the same session; the players then change server. The late copy of the old save must change nothing: the story of the mutant `Session_NoRevisionGuard`. |
| `lateAcquire` | P1, E2, P3 |  | Write 1 of each of three players' loads raises while it is still on its way (`lateCommit`) and lands 20 to 25 seconds later; the retry takes the record, the player plays a few seconds and leaves, and the old copy lands on the released record. It must take nothing (design 6.1, `AcquireInput.basis`); the players then come back on another server and load at once. Before the fix it breached P1 on seeds 1 to 3 of 3 on `kura` (3 locks taken outside a load each, the next loads waiting 37 s for the ghost's lease); found by `soupSwarm` seed 6 of GitHub run 48784837712. The TLA+ variant is `Session_LateClaimTakes`. |
| `massDepartures` | E3, P3 |  | Twenty-six of thirty players leave within seconds and join another server; the four who stay must still be saved on time, and one of them is later taken by another server. |
| `repeatedSaveFailures` | E1, E2, E3 |  | Four writes out of five fail on one server for fifteen minutes, some after they landed; players leave it for another server, and half the time it then crashes. |
| `failedSaveThenTransfer` | P2 |  | The writes of a server start failing, a purchase makes one player's save fail at once, and that player then gives, drops and deposits: value cannot move until a save succeeds. |
| `serverLosesDataStore` | P2, P5 |  | One server loses the data stores but keeps its players; one of them leaves for a server that still has them. |
| `dataStoreOutage5Min` | P5, E5 |  | Every data store call of the experience fails for five minutes. |
| `dataStoreOutage1Hour` | P5, E5 |  | Every data store call of the experience fails for an hour. |
| `failedRead` | E5 |  | A player arrives on a server that can neither read nor write that player's key for a while: nothing may be written over the data it could not read. |
| `shutdownFiftyPlayers` | E4 |  | A server with fifty players shuts down while every data store call takes one to three seconds; eight players had just left, so their releases are still in flight. |
| `matchEnd` | E1, E2, E3, P4 |  | The end of a 50-player match, as a production game saw it (roworld, credited in requirements section 0): fifty players join a fresh server within seconds and play; at the end each one earns and buys, and all leave within seconds while the server's budget shrinks with them (the fake's rate and cap follow the players connected); the fifty join a new match server at once, which loads fifty records together. On the fake the shrinking budget alone throttles nothing (a release costs one write, and 180 remain with no player), so both bursts also meet `TooManyRequests` on 30 % of the calls of both servers until 20 s after the second burst, the text the game logged. Lossless. |
| `restartAnnounced` | E8, P4 | restart | The platform announces the restart of a server with fifty players, and the restart comes up to five minutes after the announced time: every record is saved at the announcement and again as the time nears, the players who stay keep saving, and the close releases every record. |
| `restartAnnouncedSlowStore` | E8, E4 | restart | The same announced restart while every data store call takes one to three seconds, the restart coming within twenty seconds of the announced time: both saves still land, and the close releases every record. |
| `fullServerRenewals` | E10, E3 |  | A server holds the records of fifty players for an hour and nobody plays: every write is a renewal, under the request budgets of a full server. |
| `fullServerSlotRenewals` | N7 | | removed 03/12, owner |
| `reserveKept50` | E3, E6 |  | A server of fifty players whose game makes its own requests, as many writes as the default reserve of half leaves it and twice as many reads (grown to that rate over the minute of the ramp), while tools use the base of the experience and players come and go: the library never writes more than the reserve leaves it, and no request is throttled. |
| `reserveKept100` | E3, E6 |  | The same with a hundred players and a reserve of 0.7, under which a renewal every period does not fit: the renewals stretch, within the lease. |
| `teleportSaved` | E9, P4 | teleport | Players are teleported between three servers through the library: each is sent once their record is saved and released, and the destination loads it with no wait. |
| `teleportSaveFailed` | E9, E1 | teleport | The write that saves and releases a teleported player is dropped before it leaves (a full throttle queue): the teleport is cancelled, the player plays on, and is sent later. |
| `teleportSaveUnknown` | E9, E1, E2 | teleport | The write that saves and releases a teleported player raises, landed or not: the teleport is cancelled, and the player keeps a session here, loaded again when the release had landed. |
| `teleportInitFailed` | E9, P4 | teleport | A teleport fails after the record was released: the call to the platform raises, or it returns and TeleportInitFailed follows. The player never left and is loaded again here. |
| `viewWhileHeld` | A17 | view | Ten players hold, change, move and release their records on three servers while an instance of the library on each server views them and 290 keys that hold nothing, ten views a second on the server with two players: fast enough to drain its read budget to the floor of the loads. Reads of the viewing server fail 30 % of the time and saves of another fail as often for a minute, then a server freezes and its players move. |
| `sharedBank` | P6 | shared | Eight players on three servers earn coins, then deposit into and withdraw from one guild bank, the coins moving with their records through `applyFor` (design 34). For 100 s every write of the shared keys fails a quarter of the time before it lands and a quarter of the time after; one server crashes and its players move; another freezes with its players gone elsewhere, then thaws. At the end every player comes back to a fresh server long enough for what waits in their record to be answered. |
| `sharedCounter` | P6 | shared | The same story, where the players hatch eggs that a counter adds through each player's record (`applyFor`); the server path with no player was removed on 2026-12-03. |
| `sharedMembers` | P6 | shared | The same story, where the players join and leave a guild of six, and now and then deposit: a join that finds the guild full is given back. |
| `sharedBankCached` | P6 | shared | `sharedBank` with more withdrawals (one deposit for two), a tenth of the shared writes failing before and as many after instead of a quarter, and the guild's key cached 6 to 12 s by each server instead of 0 to 4: past the 6 s between two writes of a server, so the shared transform runs on a stale cached value. See [point 3](#3-linearizability-sertsimlinearizable-built). |
| `worldRecord` | T4, P1, E3, E4 | worlds | The world "w-1234", in a store of worlds, held in turn by four servers no player joins: each loads it with `loadAsync`, adds to it every few seconds through an operation and lets the periodic saves carry it. The first shuts down, half the time while the next is already asking for the record; a tenth of the writes of the second fail before they land and as many after, then it crashes and the third waits for its lock as for a player; the third shuts down and the fourth reads it back (`checkWorlds`). |
| `awayTimeSkewedClocks` | A20 | awayTime, transfers | Twelve players leave and come back on three servers whose clocks are an hour apart (one on time, one ahead, one behind), receive gifts while they are away (deposits in their inbox), and one server crashes at a random time: its players are taken over on a new server. Each load is told its time away. |
| `ordinaryActionSpam` | A1, E6 |  | A player earns two thousand times in a row, in one thread of the server: no earn may yield, and the run may not cost a single data store request. |
| `tradeSpam` | E6 |  | One player asks for nine hundred deposits of one coin in a minute, an action that writes at once: the request budget every player of the server saves with must not run dry. |
| `unboundedList` | E7 |  | A player keeps writing notes of 400 KB until the profile passes the 4 MB a key can hold, then changes server. |
| `refusedString` | E7 |  | A player writes a note whose bytes are not valid UTF-8, which a data store refuses, then changes server. |
| `giftThenCrash` | T1 |  | A gives coins to B, B leaves and is saved, then the server crashes before A is saved. |
| `replayedDelivery` | T3, E2 | transfers | A player sends gifts to a player of another server, who then leaves; most deliveries land and raise, so the sender delivers again: each gift is credited once. |
| `lateRedelivery` | E2, T3 | transfers | The first delivery of a gift is held on its way for about a minute while a second gift follows; the late copy lands after everything else and must change nothing. |
| `floodedInbox` | T3 | transfers | Six players send a hundred and fifty gifts of one coin to a player who is away, who then comes back: no gift is lost or doubled, and the record still loads. |
| `receiptReplay` | E2, T5 |  | Players buy products while the platform misses half the answers and one write in five raises after it landed; receipts are replayed on rejoin, also on another server. |
| `receiptGrantImpossible` | T5 |  | A player buys on a server whose saves cannot land, and the server then crashes: the answer must have been NotProcessedYet, never PurchaseGranted. |
| `shutdownDuringPurchase` | E2, E4, T5 |  | Six players buy a product while every data store call takes up to three seconds, one more buys as the server shuts down within two seconds; they reconnect elsewhere, where the platform asks again for what it still owes. |
| `refund` | T6 | refunds | Two purchases are refunded, one while its buyer is connected and one while the buyer is away: each withdrawal must be in the profile once. |
| `ordersWhilePlaying` | T3, X4, T6 | orders, refunds, teleport | Support grants coins by orders from a server and over Open Cloud on the simulated service while players play, move and their server crashes, with one write in twelve landing then raising; an order goes to a player who never played, a player is held then lifted, a purchase is refunded twice. Each order is credited exactly once at rest, nothing leaves a record on hold, and the refund takes back once. |
| `transactionInterleaved` | T2 | transactions | A trade goes through the library's transaction across two keys while, at a step the seed picks, the server crashes, another server writes one of the keys, or another server asks for one of the profiles. The trade must be whole or absent. |
| `sameItemTwoTrades` | T2, I1 | transactions | Two players buy the same item from a third at the same instant, and half the time the server then crashes: the item ends in one place and each trade is whole or absent. |
| `orphanTransaction` | T6, T2 | transactions, sweep | A server crashes in the middle of a trade; one of the two players comes back, the other never does, and a day later the sweep runs: no record may stay prepared. |
| `rolloutUnreadable` | S3 | twoStep | During a two-step rollout one server of the new build cannot read the rollout key for two to five minutes, past the two minutes after which its `rolloutSwitch` answers nil, while the pair of the new build is switched on: it keeps the pair it wrote until it reads the key again. |
| `corruptSlice` | I4 |  | The coins of a stored profile are replaced by text; the player joins a server, then another: the record must stay as it is, and nobody plays on it. |
| `repairWhileLoading` | I4 | repair | A stored profile is made corrupt; servers refuse to load it while support reads its quarantined copy, makes its coins add up from its own records and writes it back as the player tries to join. The repaired record loads, and is no longer corrupt at rest. |
| `validateBrokenForAll` | I4 |  | A build whose validation refuses every record is deployed on one server; six players arrive there, are sent away, and go back to a server of the good build. |
| `unknownSliceKept` | S1 |  | A stored profile holds a slice this build does not declare (another place wrote it); the player plays on two servers: the slice must still be there. |
| `failingMigration` | S2, S5 |  | A new build runs two migrations, and the second throws half way; two players meet it, are sent away, and go back to a server of the old build. Another build has a step that leaves the refunds as text and says it succeeded; two more players meet it. On the core, each step of the game's migrations has the game's validation as its validator, so the load is refused at that step. |
| `rollbackAfterPartialMigration` | S3 |  | A build with a migration reaches one server, one player in ten loads there, and the deployment is rolled back: that server shuts down and everyone is on the old build again. |
| `placesPublishedApart` | S3 |  | Two places of the universe run at once, one published with a migration and one without; players teleport between them. |
| `sliceRenamedDuringRollout` | S6, S3 |  | Two builds are live during a rollout, and the new one renames the slice of the game's data or marks the profile (a library with no slices). The core moves it, from the retired slice `game` to `progress`, counted by its coins and items (design 30.13). Players play, give and move between the builds; the old build meets records the new one moved and must refuse them. A record that holds the game's data under both names counts as corrupt, so a rename that copies instead of moving is a violation. |
| `twoStepRollout` | S3 | twoStep | A build that appends a serializer entry and a migration step with its way back rolls out in two steps next to the build before it, both with `rollout = "twoStep"`, while players teleport, rejoin and move value between them: the new build published with its switch off, the switch turned on while old servers still run, the old servers drained, then a rollback that brings the old build back. See [The two-step deployment](#the-two-step-deployment). |
| `erasureWhileConnected` | X5 | erasure | A player's record is erased while the player is connected; the server keeps saving, the player leaves, and the same person comes back later as a new player. |
| `erasureWhileHeld` | X5 | erasure, teleport | Erasures asked while the player plays here, plays on another server, moves between them or was on a server that crashed: refused while a live session holds the record, done once nobody does, and the player who comes back starts anew while the gifts of others still arrive. |
| `restoreWhileHeld` | X2, P1 | restore, teleport | An admin restores three players to the version their key kept an hour earlier while they play, move, join again at the instant of the restore or were on a server that crashed, then once nobody plays: a record a live session holds is never taken, a session older than the restore never writes over it, nothing is granted twice. |
| `scopedIdPlayer` | N1, N2 |  | A player with a ten digit id and one with a thirteen digit id, as a scoped id may be, hop between three servers: each key reads back as its player, and nothing is lost. |
| `nameVersionChanged` | N5 | naming | A server starts on a build whose data version changed, with no stated reset, and a player joins it: it must not hand out an empty profile as if nothing had happened. |
| `slotLifecycle` | N7, N8 | | removed 03/12, owner |
| `soup` | P1, P2, T1, I1, E1, E5 |  | Twenty minutes of everything at once on three servers and ten players: joins, leaves noticed or not, crashes, freezes, short outages and lost messages. |
| `soupSwarm` | P1, P2, T1, I1, E1, E2, E5 |  | The soup, where each seed turns each kind of fault off or on at one of three levels (errors and outages, committed errors, late commits, delays, transforms run twice, freezes, crashes, the cache's lifetime, lost messages, clock jumps): combinations no story aims at. See [point 4 of sert's ideas](#4-faults-that-vary-from-one-run-to-the-next-swarm-testing). |

The transfers module and the dropped items have scenarios of their own, with their own checks and
their own command (`lune run transfers`): see [`transfers.md`](transfers.md). They run on the core
of the library, each server made by `createStore` over the same fake data stores.

### Scenarios of the mining commit

The terrain of a world as Kura records and the blocks players mine and place
([recipes](guides/recipes.md#terrain-as-records)) have a scenario of their own, `miningCommit`,
with its command (`lune run mining -- sweep`, `replay <seed>`, `cost`) and its folder
(`bench/mining`). Three stores on each server, `players`, `worlds` (a chest, the ground) and
`regions` (one record per region, its blocks as bytes), and the transactions module over the
three. Two servers take the world in turn; on each, four players mine and place blocks at random,
use what they mined at once (craft, give to another player, put in the chest, drop), take items
back from the world, move between regions so that regions load and release, leave for a while or
all at once, and the game commits every 10 s. Each server may crash at any write of the records,
at once or a moment later, sees writes fail or answer Unknown on every store, and ends with a
shutdown or with everybody gone; each store's renewal period is drawn per seed (the owner's
10/10/30 s on half of them, any of 10, 20, 30 s on the others). A fresh server then loads every
record, which resolves the pending trades, and releases them.

The check (`checkMining`) is exact, since every block has its own id and mining it gives the item
of that id: at rest every block the world was made with is in exactly one place, a cell of its
committed region or an item of a record (T2 for a copy or a loss), no record holds a pending
trade (T6), no id appears that no block had. The naive library applies the block change to the
region and the item to the player at once, each saved by its own store's renewal.

**40 seeds** (run-heavy, commit `be86f7b`, 2026-12-03): the pattern, 0 seeds of 40 with a
violation, over 2,748 blocks mined, 560 placed, 2,898 uses of an item done (2,357 trades and 541
crafts, many at once after the mining), 1,412 commits done and 133 refused or unresolved (each changed nothing), 136 records
resolved at their load, 40 crashes, 19 shutdowns, 29 times every player left, 1,029 region loads
and 1,161 releases, 4,320 blocks checked in each run. The naive pattern: caught on 40 seeds of 40
(618 violations, copies and losses; for example seed 2, block 3011 both in its region and in the
world's chest).

### The two-step deployment

`twoStepRollout` (requirement S3, design 30.5 and 33.2) is the story of the page [Deploying a
format change](guides/deploying-a-format-change.md), on the core in the session mode (capability
`twoStep`). A build of the test game says how many entries of the bench's serializer list
(`bench/adapters/coreSerializers`) it declares and its `rollout`; a migration declares a way back when
the game has the operation `migrationDown.<name>`. A server of a `twoStep` build reads the pairs
switched on through `rolloutSwitch` (`createRolloutSwitch`), and the stage tool
`rollOut(build, back?)` switches on the pairs `store.schema()` gives for a build, or rolls a
build back to another, turning off only the pairs the other one does not write (`rollOutCore`).

- **The builds.** `old` stores the game's slice with serializer entry 1, the slice as it is, after the
  step `stamp`: the pair (1, 1). `new` appends serializer entry 2, which stores the unique items as a
  sorted list instead of a set, and the step `season`, which marks the profile and whose way back
  takes the mark off: the pair (2, 2). Both write with `rollout = "twoStep"`.
- **The story.** The tool switches on the pair of `old`, the live build, before anything else.
  Eight players join two servers of `old`. Two servers of `new` start (its pair off), and for 14
  hops players move between the four servers, by a teleport through the library or a leave and a
  join within seconds, while each hop also asks a player for a gift through the inbox to anyone,
  a trade, a chest deposit or an earn, on top of the moves the test game draws every one to three
  seconds and the renewals of every server. Then the tool switches on the pair of `new` while the
  old servers still run, and 12 more hops follow. The old servers are drained (their players
  reconnect to new servers within seconds), six hops on the new build alone, then the rollback:
  the tool rolls `new` back to `old`, and after one poll of the rollout key and more (40 to 70 s) two
  servers of `old` start; 12 hops across the four servers, then the new servers are drained into
  the old ones. Every player is first created on an old server: a new player saved by a server
  that never read the key writes the newest pair (design 33.2), a known case left out.
- **The checks.** Every invariant, and `checkTwoStep`: no load refused with `NewerData` from the
  first pair switched on until a newer pair is; no write of a game server in a pair above the
  newest one switched on, but within 60 s of the rollback. A write that leaves the record as the
  write before it left it is not judged: on kura-renew20, seed 2, a player away from before the
  rollback to 236 s after it came back to a new server, whose load wrote the record back in (2, 2)
  as it takes the lock without touching the data (design 6.1), and whose first save wrote (1, 1)
  (fixed 2026-12-03). A record the old build refuses stays
  as it was (`checkRefusedLoads`, `checkSchema`), and E1 accepts a save stored in an older pair
  through the ways back (`olderPairs`). On the history the check reads the pair of each write
  from `StoredProfile.pair` (`readCoreStored` decodes the slice through the entry its record
  names, so every check reads the game's data whatever pair it is in).
- **The tools declare the deployed build.** The sweep of the rest pass declares the build a tool
  rolled out last, or rolled back to (`platform.deployedBuild()`), the default build when no tool
  rolled one out: a sweep that declared the default build was refused, with `NewerData`, a record
  stored in (1, 1), and left the decision key of a trade aborted during a drain (seed 6 of the
  first run, T6). The other scenarios run no rollout tool and sweep as before. Since 2026-12-03 a
  key that sweep leaves is swept again by one that declares the build the players came back to,
  the one the loads of the pass ran (`restPass.spec`): after a rolled back deployment
  (`rollbackAfterPartialMigration`, seed 21) those loads had migrated every record to the newest
  build, the deployed one was refused them with `NewerData`, and the key of a trade aborted at the
  shutdown stayed. The newest build is not the first choice: one whose migration throws
  (`failingMigration`) reads nothing. The tools of the stories still declare the deployed build.

**Result.** Seeds 1 to 10 on `kura` (2026-12-02, `--jobs 2`, 77 s of runs): no violation,
no data lost, no coin duplicated or destroyed, 34 failed loads of 604, 29 kicks. The failed loads
are the refusals the story asks for: `NewerData` on an old server only between the switch of the
new pair and the drain (2, 3 and 3 on seeds 1, 2 and 3, replayed), and a few `Closing` on a
server that shuts down; none after the rollback. The check bites: with `new` writing `atOnce`,
seed 1 has 597 violations, `a save wrote a pair above the newest one switched on` among them. The
quick tier with `--expected` still exits 0 on the four adapters.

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
| `uncachedReadSeesService` | yes (the fake's own spec adds what a case cannot hold the service to: the cached read is the stale one, the fresh one is a request) |
| `updateTransformsValue` | yes |
| `updateNilCancels` | yes |
| `updateRerunsOnConflict` | yes |
| `removeReturnsOldValue` | yes |
| `transformErrorDoesNotWrite` | yes |
| `refusesUnstorableValues` | yes (the real service refuses some values and changes others; the case accepts both) |
| `storesBuffers` | yes: a buffer kept byte for byte, how JSONEncode writes buffers (level 1, the rule of the form) and the limit refusing from a JSON of 4 MiB, as run gh-46513061746-1 measured and the fakes follow; every measure in the notes of the report ([values.md](values.md)) |
| `refusesInvalidUtf8` | yes: as run gh-46517916898-1 measured, `utf8.len` refuses the same invalid sequences as in Lune and accepts a NUL byte, `JSONEncode` raises on them, `SetAsync` and `UpdateAsync` refuse them with error 104 and store nothing, valid strings read back the same, and `JSONEncode` writes the escapes the estimate counts ([values.md](values.md)) |
| `updatedTimeIsServiceClock` | yes, within the tolerance of the server's own clock |
| `updateClearsUserIdsAndMetadata` | yes |
| `userIdsPerKey` | yes: as run gh-48784768877 measured, 4 user ids accepted and 5 and 8 refused with `512: UserID size exceeds limit of 4`, by `SetAsync` and by the ids a transform returns, nothing stored; the fake enforces it with the same text. See [User ids and metadata per key](#user-ids-and-metadata-per-key) |
| `metadataSizePerKey` | yes: as runs gh-48784768877 and gh-48810381598 measured, metadata of 280 characters in 3 pairs accepted (299 bytes as JSON), 281 to 600 refused with `511: Metadata attribute size exceeds 300 bytes limit.` by both routes, nothing stored, a value of 251 characters accepted, 150 characters of a two byte character refused; the fake counts the JSON of the metadata and refuses 300 bytes or more |
| `hourlyVersions` | could, but not by this route: it waits for the next UTC hour and a task lasts 300 seconds. The `versionPerWrite` measurement covers what fits |
| `committedWriteThenError` | no: needs `faults` |
| `errorBeforeWrite` | no: needs `faults` |
| `lateCommitLandsLater` | no: needs `faults`, fake only. A late `UpdateAsync` lands after a newer one and runs its transform again on the newer value |
| `experienceBudgetThrottles` | no: needs `limits`; on a live experience it would burn the budget every server shares |
| `serverQueueOverflows` | no: needs `limits`, for the same reason |
| `storePerPlayer` | yes, written and not run yet: the first write to each of twenty new stores of the run (`rbxpd-ci_<run>_own1` to `own20`, which the cleanup finds under the run's prefix), then `ListKeysAsync` on one of them, how long a key written and a key removed take to show, and what one listing costs, all in the notes; it fails only when a new store refuses a write or a listing never catches up within a minute, which would select the fallback naming of design 29.3 |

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
9. **Q9.** Which family of request budgets the engine counts a call against. Kura's budget port
   (`createRobloxServices`) reads `GetRequestBudgetForRequestType` with the legacy types
   `GetAsync`, `SetIncrementAsync` and `UpdateAsync`, and so do `startupBudgets` and `callCosts`;
   a production game, roworld (credited in requirements, section 0; read only), reads
   `Enum.DataStoreRequestType.StandardRead` and `StandardWrite`, and the throttle codes name
   `StandardRead` and `StandardWrite`; roworld raised the question. **Answered by run
   gh-48810381598: both families move together, and the port is right as it stands.**
   `budgetFamilies` read both families around three calls of each kind, each on a key of its own:
   a `GetAsync` drew `GetAsync`, `UpdateAsync` and `StandardRead`; a `SetAsync`
   `SetIncrementAsync` and `StandardWrite`; an `UpdateAsync` `GetAsync`, `SetIncrementAsync`,
   `UpdateAsync`, `StandardRead` and `StandardWrite` (2 of 3 calls for each, a refill hiding the
   third). The `GetAsync` and `UpdateAsync` counters read the same at every reading of the run
   (125 and 125 at the start, both 125 to 131 in `budgetRefill`, both -2 in `rerunCost`): they are
   one read bucket, `StandardRead`, and `SetIncrementAsync` is `StandardWrite`, the two the
   throttle codes name. `createRobloxServices` reads the buckets that are enforced. In `callCosts`
   of the same run a committing `UpdateAsync` on a key just written and read drew the write
   alone, so an `UpdateAsync` draws a read only when it reads the service (run 1 had seen it draw
   the `UpdateAsync` counter there too: one of the two runs met a refill).
   The fake had three independent counters, a read on the `GetAsync` counter alone and a cached
   `UpdateAsync` drawing the `UpdateAsync` counter; it now draws both read counters together, so
   they stay one bucket (above, "Budgets"). Two scenarios moved under the change. The game of
   `reserveKept100` sent its own reads at full rate from the first second, with the hundred loads,
   and overflowed the queue of the read bucket once the loads drew it; its game now grows to its
   rate over the ramp, as a game's requests do while its players arrive. An intermediate version
   that drew the `UpdateAsync` counter on a cached update as well made `viewWhileHeld` breach
   A17 on every seed (the views read the `GetAsync` counter while the other one ran dry), which
   the run does not support: the counters never parted.

### User ids and metadata per key

Two limits that sert's simulation claims (docs/bench.md, "Reuse of sert's simulation", point 6;
sert was only read, the hint is its), measured by run gh-48784768877 of the conformance workflow
and enforced by the fake since. Documented figures read on create.roblox.com on 2026-12-11:

| Limit | sert | Roblox's documentation | Measured (gh-48784768877, gh-48810381598) |
|---|---|---|---|
| User ids per key | at most 4, error 106 beyond | no figure. [Error codes and limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits) lists error 512 `UserIdLimitExceeded`, "UserID size exceeds X limit", without X; 513 `AttributeFormatError` for an id that is not a number. Error 106 there is about the page size and the bounds of an ordered data store. The [data stores guide](https://create.roblox.com/docs/cloud-services/data-stores) names the user ids (third argument of `SetAsync`) and the metadata (a `DataStoreSetOptions`, fourth) and gives no figure | **4**: 5 and 8 refused with `512: UserID size exceeds limit of 4` by `SetAsync` and `UpdateAsync`, nothing stored. sert's figure, not its error code |
| Metadata | 300 bytes | 50 characters for a key, 250 for a value, **300 characters in all** ("there's no limit to the total number of key-value pairs, but the total size can't exceed 300 characters"); error 511 `AttributeSizeTooLarge`, "Metadata attribute size exceeds X limit", X dynamic | **Under 300 bytes as JSON**: 280 characters in 3 pairs accepted (299 bytes as JSON), 281 refused (300 bytes) with `511: Metadata attribute size exceeds 300 bytes limit.` (both routes, nothing stored), 150 two byte characters (297 bytes of keys and values) refused, one value of 251 characters accepted |

What the 300 bytes are counted on: not characters (150 two byte characters are refused), not the
bytes of keys and values alone (290 and 297 of them are refused), and the documented 250 per value
is not what refuses (a pair of 252 characters passes). The JSON of the metadata,
`{"a":"...","b":"...","c":"..."}`, is 19 bytes more than keys and values for 3 pairs. Run
gh-48784768877 left any overhead of 11 to 50 bytes possible; run gh-48810381598 placed the limit
with the probes 279 to 282: 279 and 280 characters accepted, 281 and 282 refused. As JSON that is
298 and 299 bytes accepted, 300 and 301 refused: **a JSON of exactly 300 bytes is refused**, though
the error says "exceeds". Every other probe of both runs agrees (258, 259 and 269 bytes accepted,
309 and 316 refused). The fake counts the JSON (`encodeRobloxJson`) and refuses 300 bytes or more
(`checkKeyInfo`, at the service, as the value's 4 MB).

Both cases assert what was measured and what holds whatever the figure: `SetAsync` and
`UpdateAsync` agree, what is accepted reads back as written, what is refused stores nothing with
the error above, and a refusal covers every larger probe. Before the run they asserted only the
latter and noted the answers, the same pattern as `storesBuffers` and `refusesInvalidUtf8` before
theirs.

| Case | Probes | Requests |
|---|---|---|
| `userIdsPerKey` | 1, 4, 5 and 8 made-up ids, through `SetAsync` and through the ids a transform returns | 16 |
| `metadataSizePerKey` | 3 pairs (keys `a`, `b`, `c`) of 20, 250, 279, 280, 281, 282, 290, 299, 300, 301, 303, 304, 310 and 600 characters in all through `SetAsync`, 300, 301 and 303 also through `UpdateAsync`; one pair with a value of 250 and of 251 characters; 150 and 300 characters of U+00E9 (two bytes each) | 42 |

**Can Kura exceed either limit?** No, not by itself.

- *User ids.* The only writer of user ids is `carryKeyInfo`: it returns the ids the key already
  has, and only when the key has none, the one id of the player the record belongs to (the session,
  `fenceRecord` and `repairCorruptRecord` pass it; the modules `inbox` and `orders` pass nil and only
  carry). So a write carries at most `max(ids the key has, 1)`: never more than the service already
  accepted on that key, and one id on a key that had none. `SetAsync` is never given ids (the port
  `SetAsync(key, value)` has no argument for them). The erasure templates (`erasurePatterns`) are
  key patterns, `u{UserId}` per store, handed to Roblox for automatic erasure: they write nothing.
- *Metadata.* Kura creates none: it returns the metadata the key already had, unchanged, so the
  size is the one the service accepted when the game (or a tool) set it.
- What can go wrong is therefore a game that sets many ids or large metadata with its own writes to
  a key Kura also writes: Kura carries them back, and a limit that is lower on `UpdateAsync` than
  on `SetAsync` would then refuse a save. The run found the same limits on both routes, so what
  the service accepted once, Kura can carry back.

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
   and `bench/spec` under `ServerStorage.bench`, and `src/libraries` (which the fakes share with
   the library) under `ServerStorage.src`, specs left out. The cases are the files the Lune
   spec runs, unchanged; their relative requires resolve in the place as they do on disk.
   A file that loads in Lune, where the whole repository is there, raises on a server when the
   place lacks one file of its graph: the task then ends with "Requested module experienced an
   error while loading" and no case runs. It happened once the fakes took a type from
   `bench/sim/SimTypes`, a folder the place did not mount (every real run from 2026-11-30 until
   the project mounted `bench/sim`). `bench/cloud/checkPlaceRequires.spec.luau` now reads the
   project and the task scripts, follows every `require` from them (`requireGraph`) and fails
   when a file of the graph is in no `$path` of the project, is left out by it, or needs a
   library of Lune: it runs with `lune run spec -- bench/cloud`, before any run on the service.
2. The place is saved as a new version of a private test place (Open Cloud place publishing, with
   `versionType=Saved`: nothing is published).
3. An Open Cloud Luau execution task runs `bench/cloud/task/main.luau` on that version. That script
   is the one file that names Roblox APIs: it builds the engine of
   `bench/conformance/real/RealTypes.luau` from `DataStoreService`, `task`, `DateTime`,
   `HttpService` and `EncodingService`, and hands it to `runOnServer`, which is plain Luau like
   the rest of the bench.
4. `runOnServer` runs each case that needs neither `faults` nor `limits` and is not `slow`, behind
   the same port, on the real `DataStoreService`, and makes the measurements below. Every result is
   one line of JSON behind the prefix `CONFORMANCE-RECORD`, printed and also returned. What a case
   measures while it runs (`harness.note`) is a record of its own, sent at once, and the report
   lists these notes under "Notes of the cases" whatever the outcome of the case.
5. The runner polls the task, reads its logs, and runs the same cases on the fake in Lune. A case
   that passes on both sides is `pass`; one that passes on one side only is a `divergence` (the fake
   does not model the service there); `fail` is both; `skipped` and `missing` say why.
6. The stores of the run are deleted, whatever happened before.

The report is printed, written to `bench-out/conformance/results.md` and `results.json`, and on
GitHub added to the job summary. The run exits with 1 on a divergence, a failure, a task that did
not reach its end, or a store left behind. A measurement never fails a run.

Why a plain Lune runner and not jest: the cases are plain functions with their own `expect`, and
the Lune spec runner already drives them. Jest would add a package manager, the jest packages in
the place, a second way to write an assertion and a report to translate back, to run fifteen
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
little more than once a second, for about two minutes.

| Measurement | For | What it does | Requests |
|---|---|---|---|
| `startupBudgets` | Q5 | Reads the request budgets a new server reports | none |
| `updateReadsCache` | the server's cache | Reads a key the runner changes, two seconds after a first read: plain `GetAsync`, what a transform is given, `GetAsync` without the cache | about 10 |
| `staleCacheCommit` | Q8 | Three rounds: read the key to fill the cache, wait 2.5 s while the runner writes it, read what the service holds through the key's versions, then `UpdateAsync` with a transform that returns a value built from what it saw. Keeps every value the transform saw, how many times it ran, what the call returned and what the key held after | about 15 |
| `keyInfoInTransform` | A20 | Three rounds after `staleCacheCommit`: read the key to fill the cache, wait 2.5 s while the runner writes it, `UpdateAsync` with a transform that keeps the count, `Version` and `UpdatedTime` of every run, then a read without the cache. Every observation must agree with the others (one `Version`, one count; a later count, a later `UpdatedTime`): the key info a transform is given belongs to its value, on the first run and on the run after a stale read. Then a write with metadata, one whose transform returns the value alone and a fresh read: one `CreatedTime` | about 12 |
| `rerunCost` | Q1 | An `UpdateAsync` whose transform burns 1.5 s while the runner writes the key, against the same call on a quiet key; budgets read around both | at most 4 |
| `callCosts` | Q4 | Budgets around a read, a write, an `UpdateAsync` committed, cancelled and with a transform that throws (does it raise?), a removal | 6 |
| `budgetFamilies` | Q9 | Both families of budgets (`GetAsync`, `SetIncrementAsync`, `UpdateAsync`; `StandardRead`, `StandardWrite`) read around three `GetAsync` without the cache, three `SetAsync` and three `UpdateAsync`, each on its own key: in how many calls each counter fell, the net drawn, the types the engine cannot read | 9 |
| `versionPerWrite` | Q6 | `Version` after each of three writes, `ListVersionsAsync`, `UpdatedTime` against the server clock; one more write after the hour when it is at most 75 s away | about 5 |
| `keyThroughput` | Q3 | Three writes of 1.6 MB to one key, 25 s each to return | 3 |
| `budgetRefill` | Q5 | Reads the budgets, waits 6 idle seconds, reads again | none |
| `filterAbsentAuthor` | - | `TextService:FilterStringAsync` with an author who is not in the server (a Luau execution task has no player), in the contexts `PublicChat` and `PrivateChat`, for a made-up id and for 0, on a plain text and one with digits; then `GetNonChatStringForBroadcastAsync` and `GetNonChatStringForUserAsync` for another absent viewer and for the author. Keeps each answer or error (requirement E11, the player text module) | none |
| `closedThreadResumed` | - | Parks a thread in `task.wait` and in a `GetAsync`, closes it at once with `coroutine.close` (what `callGame` does to game code that yields, requirement A12), then waits 3 s: whether the rest of the function ran when the engine resumed the thread, the status of the thread, and whether the task went on. An engine error, if any, is read in the task log between the two lines the case prints for each kind | 1 |
| `savePathLargeRecord` | E7 | Times the save path of the core on a record of one megabyte with the engine's own `JSONEncode`: validation, the size of a changed and of an unchanged record, `JSONEncode` of the whole, a deep copy and its freeze (`lune run savepath` runs the same measure in Lune) | none |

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
hundred and eighty data store requests from the server, at most 300 small writes through Open
Cloud, and
4.8 MB written to a key that is deleted with its store. The job takes a few minutes and is stopped
at 12.

### Triggering it

The workflow is `.github/workflows/conformance.yml`. It runs on `workflow_dispatch`, on a push
to main that touches the suite, the runner or the workflow, and every Monday at 06:17 UTC (the
datastore and core suites), so that a change on Roblox's side shows even in a week with no
change here:

```
gh workflow run conformance.yml --ref main
gh run watch
gh run download --name conformance-results
```

A dispatch runs every suite unless asked otherwise (`-f suite=all`, the default), one job after
the other: `-f suite=datastore` runs the data store suite alone, `-f suite=core` the core on real
servers alone, and `-f suite=immutability` the immutability study on real servers alone (job
`real-immutability`, artifact `immutability-results`, see section 5.5 of
[`immutability.md`](immutability.md)). A push to main runs the data store suite and the core, never
the study. The study touches no data store; its key needs only the place write and Luau execution
permissions.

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
it, saves it as a version of the test place, and runs **six Luau execution tasks** on that version,
one per role: real servers of one universe, on the same data stores. They start in **waves of at
most five** (`planWaves`, `TASKS_AT_ONCE`), since Open Cloud refused a sixth task at once in two runs of three
(requirements, section 0): A, B, C and D first, then E and F once every task of the first wave has ended. Two roles
that wait for each other before they start are always in the same wave. Each task runs
`bench/cloud/task/realcore.luau`, which builds the ports with the core's own
`createRobloxServices()`, over the engine the library finds itself (design 3.1), and hands them to
`runRole`. Roles A and B are played in a thread of their
own (see "First results of the core suite" for why); role C is played in the main thread of its
task and ends on `releaseAsync`, which is the check of requirement E12 on a real server: its task
completes only if the core wakes that thread through the engine. Everything else is plain Luau, the same files
the simulation runs.

- **No player is needed.** A role drives sessions by record id through the public API of the core
  (`loadAsync`, `update`, `saveAsync`, `releaseAsync`, `canMoveValue`, the signals). `bindPlayers` is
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
| `releaseRequest` | A, B | B loads a record A holds. A must report the request at its next renewal, stop value moving, save and release; B must acquire within a renewal period, a poll and 10 s of slack (24 s), with what A changed after its last save |
| `erroredSave` | A, B | A save of A lands and its call raises: it must answer `Unknown`, then be recognised as saved at the next write through `lastSession` and the revision. The release is made to raise the same way and must still be reported saved; B must find the record free |
| `view` | A, B | A loads a record, adds 13 coins and saves them, then keeps it while B views it with `viewAsync` (requirement A17). The view must say the record exists and is held, with the 13 coins A saved; a second view at once must answer what B kept, without yielding (under 10 ms). B then snapshots the key, which the invariants of the record judge with the others: the view wrote nothing and B never owns the record |
| `leaseUnconfirmed` | A | The acquisition lands and raises, so the load adopts the record with no lease, and the write that confirms it is held back 3 s: `canMoveValue` must answer false at every look until it is saved, and open after. A save that fails must close them again |
| `crashTakeover` | A, B, C | A is cut off without a release. B and C load the record: neither may get it before 35 s on its own clock. Value must have stopped moving on A by itself before that. The first taker is then asked for the record by the second and hands it over. A, reconnected, saves: it must be refused, and the 1000 coins it believed in must never reach the key |
| `renewals` | A, B, C | Each server holds five records of its own for 40 s with nothing changed, all three at the same time, and reads its request budgets every 5 s. Every renewal must answer `Saved` (a throttle code shows as a save that failed) and no budget may read empty. Measured: renewals per record and per minute, the lowest `UpdateAsync` budget, and how the budget moved (requirement E10) |
| `shared` | A, B, C | The three servers add to one shared counter at once, five additions each through a record each loads (`applyFor`, design 34), then release it; the first write of A lands and its call raises. Once all three are done, C reads the counter past its cache: it must hold every addition that settled `done`, and no more than were made. Measured: the additions and the count |
| `budgetHold` | D | A fourth task, whose core is given the budget port of its server (the others play without it, as the suite was first measured): it holds ten records for 220 s with nothing changed and reads its request budgets every 10 s. A task has no player, so the library measures itself against the base of the experience, and the role sets a reserve of 0.9: its allowance of 30 writes a minute is under the 60 its renewals take, so every renewal must be stretched to about 20 s and none lost, no save may fail, no budget may read empty. Measured: saves per record and per minute, the longest time between two saves of a record, the lowest reading of each budget, how many times a save waited (requirement E3). Open Cloud stops a task at 300 s, so ten minutes are two or three runs; with players in the server the measure needs a Studio or a live place |
| `support` | E, F | The tools of requirements X2 and X5 from two tasks (E and F wait for each other before they start). E loads a record, adds 17 coins and keeps it while F asks a restore and an erasure of it: both must be refused (`Held`), and E must still save. E then releases it, lists the versions of its key, restores it to now and erases it, and a restore of the erased key must be refused (`Erased`). D, E and F are tasks of their own, beside the three above |

### What is judged

`judgeRun` reads the events of every task and gives each scenario a verdict: **pass**,
**fail** with the evidence, or **inconclusive** (a role did not get that far, an injection did not
take, or two wall clocks are too close to order). Besides the check of each scenario, the five
that two servers play on one record are held to:

- **no two owners** (`checkOwners`): the spans in which two servers could both move value on the
  same record never overlap. They are read on two wall clocks, so an overlap under 2 s is
  inconclusive, and a longer one fails. An overlap can never be longer than the span of the
  later server, so every taker that loads then releases keeps the record 3 s first
  (`TAKER_HOLD_SECONDS`): released at once, it would hide a holder where value never stopped moving;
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
a broken protocol would have sent them (a takeover at 34 s, value free to move on two servers, a stale
save accepted, an epoch going down, an update lost, a landed save resolved as failed), fail the
scenario they belong to. The same scenarios run in Lune on simulated servers
(`simulateCoreTasks`), in the same waves, which is what `lune run realcore -- simulate` and the specs use: the suite
passes there before it is sent anywhere.

### Store names and cleanup of the core suite

The stores of a run come out of the core's own naming function (requirement N3), from the store
name `rbxpd-ci-<run id>` (`bench/realcore/coreStoreName.luau`): that store, then
`rbxpd-ci-<run id>.world`, the same with with `shared-ctr` for the counter of
`shared`, with `decisions` for the built-in decision store of the trade, and with `sync` for the
marks. The run id is the one of the conformance suite (`gh-<run>-<attempt>` or `local-<random>`).
At the end the runner deletes these five, plus any other store the experience lists that the
naming function built for that run, and never a store of another name. The next step of the
workflow does it again for a runner that was killed (`lune run realcore -- cleanup`, same run id).

Nothing identifies the experience in what is printed or kept: the key and the ids are replaced in
every line, the report names servers by digest, and the artifact holds the report and the events
only. The player records use made-up user ids (`1234567890` and the ids after it): no player is
involved, and the keys are deleted with their stores.

### Triggering the core suite

It is the job `real-core` of `.github/workflows/conformance.yml`, which runs after `real-datastore`
and never beside it (both save a version of the same place):

```
gh workflow run conformance.yml --ref main -f suite=core     the core only
gh workflow run conformance.yml --ref main                   every suite, the study included
gh run watch
gh run download --name core-results
```

It reads the same three secrets and needs the same key as the conformance suite. One run is one
saved place version, six tasks in two waves (the first up to about 240 s, the second about 30 s, so
about five minutes in all, inside the 15 minutes of the step), about 200 data store requests a
server, and three small stores that are deleted. Locally, with the key in the environment:
`lune run realcore`; without one, `lune run realcore -- simulate [--seed <n>]`.

### What the core suite cannot tell

- **One run is one interleaving.** The simulation sweeps seeds; here a scenario is played once a
  run, at the pace the service answers that day.
- **A crash is a cut wire.** The server that "crashes" still runs, which is the harder case for
  the lease (it can still act) and says nothing of what a real crash does to a write in flight.
- **Nobody freezes.** A task cannot stop the threads of its server and resume them.
- **Two clocks.** "No two owners" compares wall clocks of two servers, with 2 s of tolerance. The
  takeover bound and the lease of the holder are each read on one clock and need none.
- **No player, no shutdown with players**: a server with no player has the smallest request
  budgets, 60 requests a minute and a type. The `renewals` measurement takes about half of that
  on each server (33 renewals a minute for five records) and a third of the 300 writes a minute
  of an experience with nobody connected: it shows what a renewal draws and whether a throttle
  code appears at that share, not the budgets of a full server, which grow with its players
  (scenario `fullServerRenewals` on the bench).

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
| `releaseRequest` | from value stopping on the holder to its release | 0.25 s | |
| `erroredSave` | gap between the two owners, load of the taker | 3.4 s, 0.32 s | |
| `leaseUnconfirmed` | value unable to move after the adoption, until the confirming save | 4.75 s, 19 looks of 19 | 3 s held back |
| `crashTakeover` | takeover by the first taker (B) | 35.6 s | 35 s at least |
| `crashTakeover` | value stopped moving on the cut holder, after the cut | 8.4 s | before 35 s |
| `crashTakeover` | load of the second taker (C), asked and handed over | 47.8 s | |
| `crashTakeover` | stale save of the holder once reconnected | `NotOwned` | refused |
| `taskEnd` | record left held when the task ended | released 0.4 s after the end | |

What they show:

- **The protocol holds on the real service, with the production timings.** The takeover came 0.6 s
  after its bound of 35 s, on the taker's own clock; value stopped moving on the cut holder by itself 8.4
  s after the cut, long before anyone could take the record; its seven saves while cut answered
  `Unknown`, and the one after the wire came back was refused (`NotOwned`, `sessionLost`), so the
  1000 stale coins never reached the key. No two owners, no epoch going down, no write by a
  non-owner, in every snapshot.
- **A release on request is quick**: the holder noticed the request at its next renewal, and its
  release landed 0.25 s after value stopped moving. The taker loaded in 11.4 s, under half its bound.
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
- **Store names with dots** (`rbxpd-ci.player.test.v1.r<run id>`, the naming of that run): accepted. Every load, save and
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
their tasks completed. The first fix was in the suite: `runRole` plays the role in a thread of its
own, and the main thread only waits for it with `task.wait` (`runApart`, whose spec plays both
cases). The same property of the gate touched a game in one place: `closeSessions` is the
`BindToClose` callback, and it returned on the thread of the last session to end. Whether the
engine then waited for the full 30 s is not known (design, section 16).

**The fix in the core (requirement E12, design 23.3).** A gate now wakes its waiters through the
tasks port (`tasks.resume`, which is `task.spawn(thread, arrived)` on Roblox), never by
`coroutine.resume` from the thread that opens it, and `closeSessions` waits with `tasks.wait`, so
the thread `BindToClose` called returns from a wait of the engine. On the fake engine of
`runApart.spec` a waiter woken through the port returns to the engine, and one woken by
`coroutine.resume` still does not. Role C of the suite is played without `runApart` again and
ends on `releaseAsync`: the next run on real servers says whether its task completes. It has not
run there since the fix (the key is the coordinator's).

## Speed

`bench/sweep`. A sweep's unit of work is one seed of one scenario. With `--jobs` above 1 the sweep
starts that many workers (`lune run bench -- worker`), hands each one seed at a time and the next
as soon as it answers, and reads back the outcome of each run: its violations, its measures, its
length. `summariseSeeds` folds the outcomes in the order of the seeds, whoever ran them, which is
what makes the report the same byte for byte. Numbers cross the pipe as `%.17g` text
(`exactNumber`), which reads back exactly, and the reader refuses a field missing, mistyped or
unknown. Every measure is in one list, `InvariantFormat.METRICS`, which the digest, the pipe and
the summary all go through and a spec holds to the measures of a real report. A run depends on
its seed only, so a worker that never ran the seeds before it finds the same history.

Nothing is dropped, nor counted twice. Every run is guarded (`runScenario`, every 4096 steps):
past its real seconds or its megabytes of heap it is abandoned, 300 seconds and 1024 MB unless
`--run-seconds` and `--run-mb` say otherwise (`SimFormat.RUN_LIMITS`, the one default of every
run). A seed that ends without an outcome is a `RunFailure` of a kind (`SweepTypes`): the run
threw, passed its time or its heap, did not come to rest; its worker died, was killed, answered
what cannot be read or for another seed, could not be started or spoken to; or no worker was left
to run it. Each is listed at the end of the report with its kind, left out of the summaries, and
the sweep exits with 3. A worker ends after a failure, and the next seed goes to a fresh one.

When a run overstays its limit by 30 seconds, its guard could not act (a thread that never
yields), and the sweep acts: it fails the seed, kills the worker and starts a fresh one at once.
It never waits for the output of a killed worker to end. A launcher in front of Lune (a rokit
shim) may keep that output open after the kill, the Lune behind it still running: the sweep goes
on regardless, and the reader blocked on that output is left behind. To kill the run itself, the
sweep starts the Lune binary rather than the shim: `--lune`, else `LUNE`, else the binary rokit
installed for the version of `rokit.toml`, else `lune` on the path.

**What the guards do not cover.**

- The heap guard reads `gcinfo`, the Luau heap of the whole process: garbage not yet collected
  counts, and so does what earlier runs of the same process left. In a worker, which runs one
  seed after another, a run may be abandoned a little early; in one process (`--jobs 1`, the
  specs) the limit holds for the process more than for the run. It is not the memory the system
  sees either: the process takes more than its heap.
- The guard runs between two steps of the scheduler. A thread that never yields never gives it
  the hand: in a worker the sweep kills it after the grace, but with `--jobs 1` nothing does, and
  the sweep hangs. Run a suspect scenario with workers, or under an outside time limit.
- Every worker may reach its heap limit at once, so a sweep starts no more workers than the free
  memory holds at `--run-mb` each (`capJobs`, read once at the start on Linux and Windows), and
  says so when it starts fewer than asked.

**What the time went to.** Measured before any change (3 seeds of every scenario): the simulation
took three quarters of a run, `readFacts` a sixth, the checks themselves a twentieth (they already
run once, on the finished history). Inside the simulation, `stableEncode`, the bench's stand-in for
the JSON of a data store, took a third of a run on ProfileStore and two thirds on the naive
module; the deep copies came next; the scheduler's heap and the history were small. A run on
ProfileStore is then mostly its own frame loop: one thread per frame and per server.

**What was changed, and what was not.** `stableEncode` is now a fast path that remembers the text
of strings and numbers and hands any value it would refuse to `encodeStrictly`, the original
encoder kept as the reference; a written value is encoded once instead of twice; a deep copy
copies leaves without a call, in the same order. The model, the draws of the seed, the history
and the checks are untouched. Sharing copies between the stores' record, cache and history was
left out: it would save little and rests on nobody changing a shared table.

**How the speed is kept honest.** `bench/sweep/fingerprintRun.spec.luau` holds the digests of the
history and of the report of sixteen runs, taken before any change made for speed, across every
adapter and with the cache off; `fakes/stableEncode.spec.luau` compares the two encoders on random
values, refusals included, and on recorded histories; `sweepInParallel.spec.luau` compares a sweep
in workers with one in a single process and makes each kind of worker failure happen. Before
merging the change, the fingerprints of every run of 40 seeds of every scenario, on every adapter
and with the cache off, were compared before and after: 9600 runs, not one digest changed, and
the reports of ProfileStore and of the naive module were the same file, in one process and with
8 workers.

Timings of a full sweep (40 seeds of every scenario), on a 16-core machine, before the change,
after it in one process, and after it with 8 workers:

| Adapter | Before | After, one process | After, 8 workers |
|---|---|---|---|
| `profilestore` | 340 s | 289 s | 59 s |
| `naive-modules` | 790 s | 444 s | 78 s |
| `profilestore-60`, `naive`, `naive-transact`, `profilestore --cache off` | | | 66 s, 28 s, 66 s, 57 s |
| Quick tier, `profilestore` | | 23 s | 5 s |

These timings predate the measured stored size of the values (batch 2): each write of the fake now
encodes twice, once to refuse what the service refuses and once to measure the stored form, so
re-measure the table before comparing a later speed-up with it.

## Empty renewals

How many of the data store writes of the core carry no change: the number that says whether a
heartbeat elsewhere (a MemoryStore key per server) could take over the renewal of the lease
(E3, E10, P2, P3) and leave the data store only the writes that change data. Measured on
2026-12-02, mission 84, at commit `5bd3d54`, five seeds of each scenario:

    lune run renewals -- 5 <scenario> [<scenario> ...]

The core counts each write it sends (`saveSession`): `saves.empty` when no slice changed since the
last confirmed write (the write only renews the lease), `saves.changed` for a periodic renewal
that carries changes, `saves.asked` for a save asked for that carries changes (a move of value, a
purchase, a teleport, `saveAsync`), `saves.release` for a release. A change a plug-in made to its
zone alone counts as empty. The minutes of the sessions come from the commits of each player key
(`bench/sweep/countSaves.luau`). "Saved" is what a heartbeat would take off the data store: the
empty writes, per player and per minute of held session.

| Scenario | Writes / player / min | Empty share | Renewal changed | Asked | Saved / player / min |
|---|---|---|---|---|---|
| `fullServerRenewals` (nobody plays) | 6.79 | 99.5 % | 0 | 0 | 6.75 |
| `reserveKept50` (players come and go, no play) | 6.95 | 93.2 % | 0 | 0 | 6.47 |
| `reserveKept100` (renewals stretched by the reserve) | 5.85 | 94.2 % | 0 | 0 | 5.51 |
| `changeOfServer` (test game) | 14.80 | 4.5 % | 832 | 4,297 | 0.67 |
| `gameUpdate` (test game) | 15.97 | 4.9 % | 768 | 5,097 | 0.78 |
| `teleportSaved` (test game) | 13.97 | 4.7 % | 742 | 3,280 | 0.65 |
| `massDepartures` (test game) | 12.51 | 6.3 % | 6,263 | 29,186 | 0.79 |
| `restartAnnounced` (test game) | 12.51 | 6.7 % | 6,000 | 36,351 | 0.84 |
| `rapidRejoinSameServer` (test game) | 15.73 | 5.3 % | 216 | 1,379 | 0.83 |
| `scopedIdPlayer` (test game) | 9.71 | 1.6 % | 303 | 516 | 0.15 |

Two regimes and nothing between. A held record nobody plays on writes only renewals, 6.8 a
minute (one every 10 s less the jitter), every one of them empty. A player of the test game, who
acts every one to three seconds, writes 14 to 16 times a minute and about 95 % of those carry a
change: most are saves asked for, since every move of value (gift, deposit, trade, purchase) is
saved before it leaves (A9), and the periodic renewal almost always finds a changed slice. A
heartbeat would save 0.15 to 0.85 writes per active player per minute, 2 to 7 % of their writes.
The one mixed case was `slotLifecycle` (removed 03/12 with N7, owner), where a third of the writes
were empty.

The test game is far busier than a real player, so the active rows are a lower bound on the share
of a real game. For a real one, voxel-engine (read on 2026-12-02, no run): its player save holds
`position`, `rotation`, `dimension`, `inventory`, `palette`, vitals, effects and experience, and
its own saver rewrites it every 30 s with `lastSeenAt` set to the time, so as it stands every
write is a change. Moved onto the core with `lastSeenAt` left to the record's own stamp, a player
idle in a menu or AFK at full health with no effect running changes nothing (nearly 100 % empty,
6.75 writes a minute saved); a player who explores moves at every period, and one who builds also
changes the inventory, so both are dirty at every renewal (close to 0 % empty). A field written by
a timer, as `lastSeenAt` is today, would make every record dirty at its own period: at 30 s, one
renewal in three.

What the saving is worth: the experience write budget grows by 20 per player per minute, and a
player nobody plays for costs 6.8 of them; the 13 left over are not used by that player either. The
writes a heartbeat saves are those of idle players, whose budget is idle too; when the budget is
tight, the players are active and their renewals carry changes. The heartbeat is not built (the
report of mission 84 says why); the counts stay, for a real game to measure its own share.

## The renewal period

The range the option `renewSeconds` accepts (10 to 60 s, `SessionFormat`) is the range the lease
and renewal scenarios ran at with no violation (60 s: every scenario, below). Measured on 2026-12-02, mission 102, seeds 1 to 10
of each scenario on the factories `kura` (10 s), `kura-renew20` and
`kura-renew30`:

    lune run bench -- sweep --seeds 10 --adapter kura-renew30 --scenario renewalFailing

Scenarios run at 20 s and at 30 s: `clockSkew`, `frozenServer`, `frozenServerBuffered`,
`fullServerRenewals`, `lostReleaseMessage`, `renewalFailing`, `renewalPeriodMixed`,
`reserveKept50`, `reserveKept100`, `serverCrash`, `stolenReleasedThenOldWrites`,
`unnoticedDeparture`, `restartAnnounced`, `restartAnnouncedSlowStore`, `shutdownFiftyPlayers`,
`gameUpdate`, `massDepartures` and `soup`. Violations: none, except one at 30 s, seed 9 of
`restartAnnouncedSlowStore` (T2): a trade prepared one second before the shutdown, its abort
written 4.7 s after the release began on the slow store, and the release, which waits 5 s for the
decision to reach memory, wrote the record still prepared. Nothing was lost: the next holder read
the abort from the decision key and resolved it. Seed 9 passes at 10 s and at 20 s. **Fixed**
(2026-12-02, mission 110): a release now waits for a reserved slice up to one renewal period,
while it keeps `RELEASE_WRITE_SECONDS` (10 s) of its time for its write (design 7.2); seed 9 at
30 s and seed 5 at 20 s, the same breach, replay with no violation. On `kura-modules` the same
scenario breached I2 on seeds 2 to 5 (18 players): a trade committed while its participants
released, after the audit had stopped at its `beforeClose`, so its two events never left; the
audit now sends what waits as each session of a shutdown ends (design 11.5), and the four seeds
replay with no violation.

| Period | Share of the experience's writes (`fullServerRenewals`) | Of the server's requests | Data lost at worst | Slowest load after a crash or freeze |
|---|---|---|---|---|
| 10 s | 26.3 % | 16.6 % | about 10 s | about 35 s |
| 20 s | 12.9 % | 8.1 % | 17 s | 67 to 70 s |
| 30 s | 8.6 % | 5.4 % | 32.7 s (`renewalFailing`) | about 100 s (142.5 s once in `soup`) |
| 60 s | 4.4 % | 2.7 % | 38.1 s (`renewalFailing`), up to a period and its stretch | 188.5 s (227.8 s once in `soup`) |

The two ends of the range: under 10 s the renewals of a full server alone take more than the 35 %
of a player's writes the library allows itself (E10); over 60 s the wait for a record a crashed server
held passes three minutes, and no run covers it. `renewalPeriodMixed` runs servers of 10 s and of
30 s side by side and freezes each in turn while one of its players moves: without the lease
written in the record (`owner.lease`), a 10 s taker takes the record after its own 35 s while the
30 s holder still lets value leave, and seeds 1, 3 and 5 breach P2. The checker of E8
(`checkRestart`) takes the period of the adapter as its lead: with a fixed 10 s it reported a
breach at 20 s on every seed of `restartAnnounced`, though the library saved one period ahead as
it should.

**60 s, every scenario, 40 seeds** (2026-12-03, mission 154, for a store of records that are
cheap to lose: the regions of a world):

    lune run bench -- sweep --expected --adapter kura-renew60

The first sweep breached E1 in `restartAnnouncedSlowStore`, seeds 12, 38 and 40: a save reported
`Saved` with a snapshot the key never held. The library wrote what it should; the adapter was
wrong. A save skips the `beforeSave` collector of a slice a plug-in reserves (a gift in flight)
and writes the slice as memory has it, while the adapter reported the snapshot of the last
collector call, that of the save before. At 60 s the second save of the restart, one period ahead,
falls among the slow saves and gifts of the scenario, which the shorter leads did not meet on
these seeds. The adapter now also takes the snapshot in the instance's `beforeSave` hook, which
runs in each save that keeps the session just before the collectors (not in the hook of a
release, which runs when the release is asked for, maybe while a save is in flight). The three
seeds replay with no violation, and the whole sweep passes again: no violation in any of the 70
scenarios. `kura` (10 s) passes `restartAnnounced` and `restartAnnouncedSlowStore` on 40 seeds with
the new adapter.

The expected effects of a longer lease, none a violation: the slowest load after a crash or a
freeze is 188.5 s (`serverCrash`, `frozenServer`, `renewalFailing`: the lease of 180 s and the
margin of a takeover) and 227.8 s once in `soup`, under the load timeout of 240 s; a holder whose
renewals fail stays served for up to 195.3 s after another server took its record
(`renewalFailing`, the stale window), but it stopped letting value leave five seconds before its
lease ended, so nothing it serves moves value (P2); the most a crash lost is 26.8 s of play in
`serverCrash` (median 10.4 s) and 38.1 s in `renewalFailing`, and 95.3 s once in `soup`, where
saves also fail during an outage. A normal handover does not wait: `massDepartures` 54 s at worst,
`changeOfServer` 0.8 s. The capacity of a server at 60 s is in
[recipes](guides/recipes.md#how-many-records-a-server-can-hold).

## Record overhead

`lune run overhead` (`bench/overhead`) measures what a library keeps in a player's record besides
the game's slices, with the length a data store counts against the 4 MiB of a key: the length of
the value's JSON (requirements, section 0), through the emulation of `HttpService:JSONEncode`
(`bench/fakes/encodeRobloxJson`). It takes a second and its figures are the same on every machine.

- **The library's records are the ones it wrote.** A memory world with job ids of the length of a
  GUID and user ids of ten digits; a slice of coins. *Fresh*: a game with the core only, a player
  loaded for the first time and saved once. *Typical*: the core with receipts, the inbox and
  orders, a player and a friend on one server for an hour: 3 purchases, 2 gifts sent, 2 received,
  one support order applied, measured while the record is held. *Worst*: the typical record with
  each zone replaced by one at its bound, entries of the stored shape the module types give
  (`buildWorst`): 500 purchase ids, 20 targets in `sent` and 200 sources in `applied` with
  their floors, 20 outgoing and 100 incoming transfers, 50 parked, 100 orders of 500 bytes, 500
  done and 50 refused summaries, a hold, a transaction of four participants and 20 outcomes, 50
  items on the ground. Sequence numbers have 13 digits
  (milliseconds). The zones the game's catalogue bounds are taken at stated counts: 10 gift
  products, 20 passes. The arguments of a transfer are those of the hour (`{ amount = 50 }`): the inbox bounds the count of
  its entries, not their size, so a game whose transfers carry more adds that many bytes per entry.
- **ProfileStore's records are built from its code, never by running it**
  (`profileStoreRecord`): the upstream shape of 1.0.3, read in
  `bench/reference/profilestore/ProfileStore.luau` with the lines cited in the file, without the
  two fields Scribe's patch adds (`Generation`, `WriteIndex`). *Typical* adds the purchase-id list
  its [developer-products guide](https://madstudioroblox.github.io/ProfileStore/devproducts/) keeps
  in `Data.PurchaseIdCache`, with the same 3 purchases; *worst* fills that list to the guide's 100,
  a `ForceLoadSession` and 100 global updates of the same gift. Purchase ids are taken as 32
  characters for both libraries.

Run on 2026-12-02; the worst case run again on 2026-12-03, without the 5 slots of the index removed with N7:

| Library | Case | Record | Game's slices | Library | Share of 4 MiB |
|---|---|---:|---:|---:|---:|
| this library | fresh | 379 | 21 | 358 | 0.009 % |
| this library | typical | 664 | 23 | 641 | 0.015 % |
| this library | worst | 137913 | 23 | 137890 | 3.288 % |
| ProfileStore | fresh | 331 | 21 | 310 | 0.007 % |
| ProfileStore | typical | 458 | 23 | 435 | 0.010 % |
| ProfileStore | worst | 7617 | 23 | 7594 | 0.181 % |

Where the bytes go. Fresh: `meta.clock` 123, `meta.owner` 99, `meta.lastSession` 80,
`meta.written` 25, `format` 11, braces 20. The typical hour adds `meta.receipts` 124,
`meta.applied` 47, `meta.sent` 44, `meta.ordersDone` 40, and the clock grows to 147 once a write
folded the stamp of the owner's. The worst case, largest first (mission 103 brought it down from
441396 bytes, 10.5 %: orders capped at 500 bytes, refused orders kept as summaries, `sent`,
`applied`, `parked`, markers and the ground bounded, entries without their key's fields):

| Field | Bytes | Share of 4 MiB | What bounds it |
|---|---:|---:|---|
| `meta.orders` | 54011 | 1.288 % | 100 orders of 500 bytes (T3, the tunables of C1) |
| `meta.ordersDone` | 21407 | 0.510 % | 500 ids (T3) |
| `meta.receipts` | 19405 | 0.463 % | 500 ids (`RECEIPTS_KEPT`, the refund window of T6) |
| `meta.inbox` | 12810 | 0.305 % | 100 entries (T3) |
| `meta.ordersRefused` | 7159 | 0.171 % | the last 50 refused, as summaries (design 33.1) |
| `meta.applied` | 7012 | 0.167 % | 200 sources of the last 30 days (`APPLIED_MAX_PARTNERS`) |
| `meta.parked` | 6411 | 0.153 % | 50 entries (`PARKED_MAX_ENTRIES`) |
| `meta.ground` | 3561 | 0.085 % | 50 items (`GROUND_MAX_ITEMS`) |
| `meta.outbox` | 2571 | 0.061 % | 20 entries |
| everything else | 3543 | 0.084 % | transaction, `sent` and the floors, passes, gift intents, core fields |

ProfileStore keeps 48 bytes less than the core in a fresh record. The core's extra bytes are
the guarantees ProfileStore does not give: `lastSession` (E1, a save that landed and raised is
recognised), `written` (A20, whether the last write was the owner's) and the service's stamp in
`clock` (A20);
the session id itself, a GUID and a counter, appears in `owner`, `lastSession` and `clock`. Its
worst case is small because it bounds nothing a game builds on it: transfers, orders, refunds
and once-only grants live in the game's `Data` with whatever bound the game chose, and its
global updates have none.

## Known limits

- **The services are models.** Latency is a uniform draw; errors are injected, never emergent;
  there is no partial outage by region, no slow degradation, no `ListKeysAsync`, no ordered
  stores, no MemoryStore. The read cache is modelled from one run on the real service: its
  lifetime is drawn between 0 and 4 seconds, and whether a missing key is cached is not known (the
  fake does not cache it). How late a write that raised can still land, and whether the real
  service runs a late `UpdateAsync` transform again, cannot be measured (`lateCommit` follows the
  TLA+ platform, with a lateness of up to 20 s that nobody measured). The levels of the swarm
  soups are not measured either.
- **A freeze is all or nothing.** Every thread of the server stops and its clocks run on. A server
  whose Luau threads stall while the engine still answers the network is not modelled, except by
  the buffered-messages variant.
- **The unnoticed departure is a worst case.** While a server believes a player present, the test
  game keeps acting on the profile, as server-driven systems would. A real player cannot act on a
  server they left, so the P2 counts say what could leave a stale profile, not what a typical
  session would lose.
- **The test game is one game.** On a library without transfers or transactions its moves are done
  by hand and its deposits debit before they write, so the T1, T4 and I1 breaches measure the
  game's exposure during the library's failure windows, not a defect in the library's own writes.
  The same holds for what it does by hand on a library without a schema: a migration that fails
  half way is saved (S2) because the game migrated in place.
- **Most scenarios of the modules run on the naive adapter only, for now.** The transfer
  scenarios run on the core too (`--adapter kura`, through `inbox.send`). Refunds and the sweep have no real library behind them yet:
  `naive-modules` shows that their stories run and that their invariants bite, nothing more. 
- **A trade in memory is not concurrent.** On an adapter that applies steps to a mutable table at
  once, the second of two trades of the same item finds the item gone; `sameItemTwoTrades` only
  races on a library that reserves and writes.
- **Budgets are rarely the limit here.** Scenarios have at most fifty players and few servers.
  `tradeSpam` drives one server's budget to exhaustion; no scenario yet does so for the budget of
  the experience.
- **Time is coarse.** A frame is 1/30 s and the library's frame loops see it. Windows shorter than
  a frame are not resolved.
- **Seeds, not proofs.** A sweep explores the interleavings its seeds draw. A scenario that passes
  forty seeds can fail the forty-first. The TLA+ specifications (`spec/README.md`) check the
  handover and the transactions on small models, not the Luau code. See
  [Reuse of sert's simulation](#reuse-of-serts-simulation-ideas-weighed-and-built), point 1, and
  [Exploring a story's draws](#exploring-a-storys-draws-and-shrinking).
- **One language runtime.** The library runs on Lune's Luau, not on Roblox's build of it.

## Layout

```
.lune/bench.luau, .lune/spec.luau   the commands; .lune/renewals.luau, the empty renewals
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
bench/scenarios                     the scenario runner and the stories
bench/sweep                         the sweep: its workers, its summary, its fingerprints, countSaves
bench/explore                       the exploration of a story's draws, shrinking, replay tokens
bench/mining                        the mining scenario: terrain regions as records (lune run mining)
bench/overhead                      the record overhead: the list of stored fields, the measures
bench/reference/profilestore        the baseline library (third-party)
bench/spec                          the tiny spec runner and its helpers, its fixtures in fixtures/
bench/libraries                     small helpers of the bench that know nothing of it
```

One function per file, named after it; types in `*Types.luau`, constants in `*Format.luau`; specs
next to what they test as `<name>.spec.luau`.
