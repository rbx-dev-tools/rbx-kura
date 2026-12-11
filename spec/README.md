# TLA+ specifications

Two specifications of the protocols the library rests on, checked with TLC. They are the "TLA+
spec of the session handover and of the transaction" asked for in section 8 of
`docs/requirements.md`. Names follow `docs/design.md` where it has one.

| File | Content |
|---|---|
| `Session.tla` | Several servers and one record: load, takeover, renewal, save, release, teleport, the local lease. |
| `SessionRecord.tla` | The record of `Session.tla`, its two transforms, and the steps of the DataStore. |
| `Transfer.tla` | Two or three keys: the outbox and inbox delivery between two of them, and the two-phase transaction over all of them with its decision key. |
| `TransferRelease.tla` | `Transfer.tla` with the resolve in memory and the release of a participant while its transaction is decided: as built, and a proposal. |
| `*.cfg` | Models that must pass. |
| `broken/*.cfg` | Models that must fail: deliberately broken variants, and two sanity checks. |

A specification proves nothing about the Luau code. It proves that the protocol, as written here,
keeps its invariants in every interleaving of a small model, and it gives the bench the list of
variants its scenarios must also catch.

## The platform, as modelled

- `UpdateAsync` is atomic on one key. Its transform sees the current value and may cancel. There is
  no transaction across keys.
- A call may fail and write nothing, write and still raise, or raise and land later. The caller
  cannot tell these apart: all three are an error for it.
- Servers freeze for any length of time and resume, crash, and lose the DataStore (a run of failed
  calls).
- Each server measures durations on its own clock. Rates differ by a bounded factor. Wall clocks
  are not comparable, so neither specification has one.
- MessagingService is not modelled: version 1 does not use it (P5). The release request is in the
  key, and it is lost when the write that carries it fails.

## `Session.tla`

**State.** The record: `owner`, `epoch`, `renewCount`, `releaseRequested`, and `data` (the epoch
of the session that wrote the data, enough to see a regression). Each server: a phase (`idle`,
`loading`, `active`, `releasing`, `resolving`, `done`, `dead`), its session epoch, its write revision, what it
observed of the holder, one call in flight or one reply not yet handled, and one call that raised
and may still land.

**Time.** Three local ages per server, in local clock units: `lease` (age of the confirmed lease),
`pend` (time since the call in flight was sent) and `wait` (time since the holder was observed
unchanged). `Tick` adds to each age a rate picked per server in `Rates`: the ratio between the
largest and the smallest rate is the drift. Ages saturate, so the state space is finite. A frozen
server takes no step and its ages keep growing.

**Actions.** `StartLoad`, `SendClaim` (write 1: take a free record, ask for a release, or take over
when the observed `<<epoch, renewCount>>` stayed the same for `Lease + Margin`; it carries the
epoch of the fresh read it was decided on), `ReadAdopt` (that read finds the record already the
server's: nothing is sent, the session is adopted), `SendWrite` (write
2: a save or a renewal, they are the same write), `Leave` and `Yield` (save and release in one
write), `Teleport` and `Resolve` (below), `RetryRelease`, `HandleReply`, `ValueExit`, `DsApply`, `DsFail`, `DsLoseReply`,
`DsTimeout` and `LateLand`, `Freeze`, `Resume`, `Crash`, `Tick`.

**The rules it encodes.**

- A write commits only if the stored owner and epoch are the writer's (an absent lock is not the
  writer's), and only if its revision is above the stored one.
- The holder's lease starts at the time read before the call was sent, and only when the call is
  confirmed.
- The taker's wait starts when the reply arrives, restarts when what it observed changes, and the
  takeover is conditional, inside the transform, on the record still being what was observed.
- A value leaves only when `phase = active`, the lease age is below `Lease - Margin`, and the last
  write was confirmed.
- A session acquired through "an earlier attempt landed" has no lease until a write is confirmed.
- A claim takes the record only in the epoch of the read it was decided on. A claim that lands
  after the record moved on answers `moved` and writes nothing (hole 7).
- The holder that reads a release request stops value moving first, then saves and releases.
- A teleport (requirement E9, design 23.1) is one try to save and release that the holder may
  cancel. `DsFail` may tell the caller that the request never left (a full queue, a refused
  value): the session is then active again, with no confirmed write. On any other error the
  outcome is unknown: the session is `resolving`, sends ordinary saves with new revisions, and no
  value leaves until one is confirmed. A save that commits proves the release had not landed, and
  the revision guard keeps it from landing later; a save that finds the record no longer its own
  ends the session. The constant `Teleports` turns the step on; with it off the model is the one
  of version 5, state for state.
- With `ExitBeforeSnapshot`, value may also leave a session whose release was asked for, until its
  first release write is sent: the decided steps of a transaction, which a release waits for
  (`Session_decided.cfg`). The rule of the other models is unchanged.

**Abstractions.**

- A session is identified by its server and its epoch. The design gives each load an id; the pair
  plays that part. A crashed server never comes back: a new process is another server, as a JobId
  is never reused.
- `renewCount` stands for both `meta.owner.renewCount` and `lastSession.revision` of the design:
  the write stores its revision in it. Both only grow within an epoch, and the taker only tests
  equality.
- `releaseRequested` is a boolean; the design names the session it targets.
- One call at a time per server and per record (the lane of the design), plus at most one late
  call.
- Not modelled: the data itself, migrations and refusals at load, the load timeout, giving up a
  release, the age credit from the service clock (design 7.5), shutdown.
- The safety models bound the epoch with a state constraint: with unbounded faults two loading
  servers can take the record from each other for ever.

**Properties.**

| Property | Kind | Requirement | Meaning |
|---|---|---|---|
| `OwnedWritesByOwner` | invariant | P1 | Every committed owned write came from the owner of the epoch. |
| `DataNeverRegresses` | action property | P1, E2 | The stored data never goes back to an earlier session, nor to an earlier revision of the same session. |
| `EpochNeverDecreases` | action property | P1 | The epoch never decreases. |
| `LeaseImpliesHolder` | invariant | P2, P3 | Whenever a server's local lease check passes, the record says it is the holder, in its epoch. |
| `NoStaleExit` | invariant | P2, P3 | No value ever left through a server that was not the holder at that moment. |
| `OneLease` | invariant | P1, P3 | At most one server passes the local lease check. |
| `NoGhostLock` | invariant | P1, E2 | The record never names as its owner a server whose session is over and that is not loading it again (a crashed server is left out: the lease frees its record). |
| `EventuallyLoads` | liveness | P4 | Under fairness and a bounded number of faults, a server that starts loading ends up holding the record (or dies). |

The check "last write confirmed" in `LeaseValid` is the rule of P2 and E1. In this specification
the ownership invariants do not depend on it: the lease alone carries them. It is there because a
failed save may be the first sign of a lost record, and because `Transfer.tla` and T1 need the
debit durable before anything leaves.

**Margins.** With rates `r_min` and `r_max`, the invariants need
`(Lease + Margin) / (Lease - Margin) >= r_max / r_min`. The models use `Lease = 3`, `Margin = 1`
and rates 1 and 2: the bound holds with equality, the tightest case. The design's 35 s against
25 s tolerates a clock ratio of 1.4.

## `Transfer.tla`

**Keys.** The constant `NParts` is 2 or 3: the keys are A and B, or A, B and C, and every
transaction runs over all of them, as a trade between a player, a world and a chest does. A trade
adds `Delta(k)` to each key: -1 to A and +1 to B with two keys; -1 to A, +2 to B and -1 to C with
three. The deltas sum to zero, so `Conservation` sums over every key, and none is zero, so a
participant applied or dropped alone shows in the total. Gifts go from A to B in both. With
`NParts = 2` the specification is the one of two keys, state for state.

**State.** Per key: `bal` (owned data). Outbox and inbox: `outbox` at the source, `inbox` and
`applied` (the last sequence number credited) at the target. Transaction: `pend` and `fut` (the
future state beside the current one), `outcome` (per transaction id: `none`, `applied`, `aborted`,
kept in the key), and in the decision key `mark` (`absent`, `commit`, `abort`) and `ackd`. The
coordinator of each transaction: its step, the decision it asks for, the decision it read, what it
reports. `net` counts the copies of each message in flight.

**Messages.** Every write to another key or to the decision key is a message: `deposit`, `prep`,
`decide`, `resolve`, `ack`, `remove`. A message may be sent again while copies are in flight, land
in any order and at any later time, land with its reply lost, or be dropped. That covers a call
that raised and landed, a call that lands after its caller moved on, and a retry.

**Actors.** The owner of each key (atomic steps `Debit`, `Merge`, `Ack`). The coordinator of each
transaction, which may be slow at any step or stop for ever (`CrashCoordinator`). Any other server
(`LiftAbort`, `LiftResolve`, `SendAck`, `SendRemove`): the concurrent writer at every step.

**The rules it encodes.**

- Outbox: the debit and the outgoing entry are one write of the source. Entries are deposited in
  sequence order, one only when those before it were confirmed. A deposit is refused when its
  sequence number is not above `applied` or the entry is already there. The owner credits the
  lowest entry and advances `applied` in one write. The source drops its entry only after a
  confirmed deposit.
- An owned write changes owned data only while no future state is stored beside it.
- Prepare is refused when another transaction is pending on the key, or when the key already
  holds an outcome for this transaction.
- The decision key is written by a compare and set: the first decision wins. The coordinator asks
  for the commit only when every prepare was confirmed.
- Whoever finds a pending transaction and no marker writes the abort in the decision key before
  touching the participant.
- Resolve applies or drops the future state and writes the outcome in the key, in one write.
- Acknowledgements are written in the decision key; the marker is removed when all are there.
- The coordinator reports what its own resolve found in a participant, never what it read in the
  decision key.

**Abstractions.**

- Sessions are abstracted away. The owner's writes are atomic, and a lifter does not have to take
  the session first, which only gives the adversary more moves.
- Balances are integers. A gift moves one unit from A to B, a trade adds `Delta(k)` to each key.
  The future state is the future balance.
- A lifter is not tied to a record: any key with a pending transaction enables `LiftAbort`, and
  two lifters that took over two records send the same abort, so they are two copies of one
  message. Two of them race with the coordinator's commit when `MaxFlight` is 2.
- The credit applied directly in memory when both records are held by the same server (design
  11.3, step 3) is not modelled; it is the inbox path with no message.
- Quotas, parked entries, the switch, the sweeper's age and the erasure are not modelled. No
  liveness is checked: an abort marker written for a transaction whose coordinator died stays
  until the sweeper, which is outside the model.

**Properties.**

| Property | Requirement | Meaning |
|---|---|---|
| `Conservation` | T1 to T4 | The balances, plus the gifts debited and not yet credited, plus the part of a committed transaction not yet applied, sum to a constant. |
| `AtMostOnce` | T3, E2 | A gift is credited at most once, and a transaction is applied at most once per participant. |
| `DebitBeforeCredit` | T1 | A gift is in an inbox or credited only if its debit is durable. |
| `AllOrNothing` | T2 | A transaction applied on one participant is applied on every other or still pending there under a commit marker. |
| `MarkerOutlivesPending` | T2 | A commit marker outlives every prepared participant. |
| `ReportMatchesKeys` | T2, A6 | The outcome the coordinator reports is the one the keys hold. |

## `TransferRelease.tla`

The release of a participant whose player leaves while its transaction is decided
(`docs/transactions.md`, item 15 and "A release that asks the decision key"). It extends
`Transfer.tla` with the resolve in memory, where `Lose(k)` was the whole end of a session, and
spells out the release of the keys in `Leavers`. One transaction (`Txs` has one element).

**State.** Per key: `rel` (`none`, `asked`: the exits are closed and nothing is sent, `sent`: a
try is on its way, `done`), `carried` (the decision the snapshot of the try on its way holds),
`skipped` (that snapshot skipped the collectors of a reserved slice), `asked` (`no`, `failed`,
`read`: the session's own call to the decision key). The history `dropped`.

**Actions.** `AskRelease`, `AskDecision`, `SendRelease`, `ReleaseFails` (nothing written, a
later try takes a new snapshot and collects what this one skipped), `ReleaseLands` (the owned
write of the snapshot, which ends the session; a try that raised and landed is followed by one
that finds the release in the key and writes nothing). Every step of `Transfer.tla` may happen
meanwhile, the in-memory resolve of the coordinator included; `Lose(k)` is now a takeover or a
crash.

**The rules it encodes.**

- A slice is reserved in the memory of a session from the start of the transaction until that
  memory holds its decision. The collectors of a try skip a reserved slice.
- As built (`Asks = FALSE`): the coordinator puts its decision in the memory of a releasing
  session at any time until the session ends, also after a try left; a try leaves whenever the
  wait of the release ends (the model has no clock: at any time).
- Proposed (`Asks = TRUE`): a try that would skip a reserved slice leaves only after the session
  asked the decision key for the abort, as a load does, and put in its memory the decision the
  key answered. The call may fail, or land with its reply lost; the try then leaves as built.
- A releasing session sends no save of its own: its tries are its writes.
- An owned write records the outcome of its memory even where the key holds neither the pending
  state nor an outcome, as `mergeTransaction` does (`OwnedResolve`). `KeyResolve` of
  `Transfer.tla` records nothing there; see below why it matters here.

**Abstractions.** Those of `Transfer.tla`. The release is a single owned write here, its session
guard taken from `Session.tla`: a try lands only while the session holds the record. A
collector is not a value: what it holds is outside the record, and `CollectorsKept` says when it
is lost. The refusal of steps at a later load, which a collector's value written under steps
still to come could cause, is not modelled: the collectors skip a reserved slice in every
variant.

**Properties.** Those of `Transfer.tla`, and:

| Property | Requirement | Meaning |
|---|---|---|
| `CollectorsKept` | A5 | A release lands without the collectors of a reserved slice only when its session asked the decision key and got no answer. |

**What TLC found while modelling it.** With `KeyResolve` for the owner's write, the proposal
lost conservation (21 states): the session of A asks the decision key for the abort while its
own prepare is still on its way; a write of A resolves A and records nothing, since the key
holds no pending state; A is acknowledged; its late prepare lands and is confirmed; the
coordinator commits; B is lifted with the abort and acknowledged; the marker is removed; the
commit lands on the absent key and creates it again, with A pending under it. The code is not
exposed: `mergeTransaction` records the asked outcome there, which refuses the late prepare, and
the revision guard of write 2 refuses a late copy of an older write of the session anyway. The
models of `Transfer.tla` never needed it, since their coordinator only meets such a key under
its own abort; a session that asks for the abort before the coordinator decided does. The
model now records the outcome, and keeps the old behaviour as
`broken/TransferRelease_RecordsNothing`.

## Running TLC

Download `tla2tools.jar` from the releases of <https://github.com/tlaplus/tlaplus> and keep it
outside the repository. From `spec/`:

```sh
java -cp /path/to/tla2tools.jar tlc2.TLC -workers auto -metadir /tmp/tlc -config Session.cfg Session
java -cp /path/to/tla2tools.jar tlc2.TLC -workers auto -metadir /tmp/tlc -config broken/Session_WallClock.cfg Session
```

`-metadir` keeps TLC's `states/` folder out of the tree. A model in `broken/` passes its test when
TLC reports the violation of the invariant its first line names. `tlc.sh` runs a list of models
and decides that for each (its header says how); with `TLC_LIMIT` it stops a model that runs too
long and reports the states it reached.

The workflow `.github/workflows/tlc.yml` runs `tlc.sh` on GitHub's runners (4 cores, 16 GB), one
job per model, with a pinned `tla2tools.jar` whose sha256 it checks. A push that changes `spec/`
runs the quick model of three participants and every model of `broken/`; the large models are run
by hand (`gh workflow run tlc.yml -f models="Transfer_three.cfg Transfer_large.cfg"`). The quick
release model runs on a push as well (`TransferRelease_quick.cfg`, 7 s). Each job
keeps TLC's output as an artifact and puts its result line in the summary of the run.

## Results

TLC 2.19 of 08 August 2024 (rev 5a47802), Temurin 25, 16 workers, breadth-first.

| Model | Size | Result | Distinct states | Depth | Time |
|---|---|---|---|---|---|
| `Session.cfg` | 2 servers, 1 owned write per session, epoch up to 2 | pass | 1,738,358 | 43 | 2 min 51 s (2 workers) |
| `Session_late.cfg` | 2 servers, late writes, 2 owned writes per session, epoch up to 2 | pass | 37,638,888 | 57 | 3 min 41 s |
| `Session_large.cfg` | 3 servers, 1 owned write per session, epoch up to 2 | pass | 73,412,216 | 45 | 14 min 49 s |
| `Session_live.cfg` | 2 servers, at most 2 faults, fairness, `EventuallyLoads` | pass | 383,959 | 45 | 28 s |
| `Session_altfix.cfg` | as `Session.cfg`, alternative fix of hole 1 | pass | 475,306 | 38 | 3 s |
| `Session_teleport.cfg` | 2 servers, 2 owned writes per session, teleports, epoch up to 2 | pass | 2,434,474 | 43 | 15 s |
| `Session_teleport_late.cfg` | the same with late writes | pass | 58,931,129 | 57 | 7 min 29 s |
| `Transfer.cfg` | 1 gift, 1 transaction, 2 copies in flight | pass | 12,060,334 | 50 | 1 min 17 s |
| `Transfer_gifts.cfg` | 3 gifts, no transaction, 2 copies in flight | pass | 1,948 | 22 | under 1 s |
| `Transfer_large.cfg` | 2 transactions, 1 copy in flight | pass | 29,768,450 | 59 | 4 min 2 s |
| `Transfer_memory.cfg` | resolve in memory, 1 gift, 1 transaction, 2 copies in flight | pass | 18,162,848 | 52 | 13 min 26 s (GitHub) |
| `Transfer_memory_large.cfg` | resolve in memory, 2 transactions, 1 copy in flight | pass | 40,655,621 | 61 | 44 min 52 s (GitHub) |
| `Transfer_three_quick.cfg` | 3 participants, 1 transaction, 1 copy in flight | pass | 218,466 | 38 | 6 s (GitHub) |
| `Transfer_three.cfg` | 3 participants, 1 transaction, 2 copies in flight | pass | 42,509,381 | 56 | 37 min 31 s (GitHub) |
| `Transfer_three_memory.cfg` | 3 participants, resolve in memory, 1 transaction, 2 copies in flight | pass | 86,263,184 | 59 | 1 h 13 min (GitHub) |
| `Transfer_three_large.cfg` | 3 participants, 2 transactions, 1 copy in flight | unfinished, no violation | 338,690,301 so far | 27 so far | stopped at 4 h 40 min (GitHub) |
| `Session_decided.cfg` | as `Session_teleport.cfg`, decided steps in a releasing session until its first release write | pass | 21,302,739 | 52 | 12 min 20 s (GitHub) |
| `Session_decided_late.cfg` | the same with late writes | unfinished, no violation | 399,940,603 so far | 42 so far | stopped at 4 h 40 min (GitHub) |
| `TransferRelease_quick.cfg` | release, proposal: 2 keys, A leaves, 1 transaction, 1 copy in flight | pass | 117,893 | 38 | 7 s (GitHub) |
| `TransferRelease.cfg` | release, proposal: 2 keys, both may leave, 1 transaction, 2 copies in flight | pass | 50,365,053 | 51 | 34 min 49 s (GitHub) |
| `TransferRelease_three.cfg` | release, proposal: 3 participants, A and C may leave, 1 copy in flight | pass | 29,776,281 | 52 | 14 min 1 s (GitHub) |
| `TransferRelease_built.cfg` | release as built: 2 keys, both may leave, 2 copies in flight, without `CollectorsKept` | pass | 18,313,793 | 49 | 7 min 14 s (GitHub) |

The safety models of the session use symmetry over the servers, and `Transfer_large.cfg` over the
transactions. Depth is the length of the longest shortest path TLC explored. A model with two
gifts and two transactions together was started and stopped unfinished after 62.8 million distinct
states with no violation: it is too large for the time it is worth.

The two teleport models were added on 2026-12-01, and every session model was run again on the
changed specification that day: the five older ones, which have `Teleports = FALSE`, found exactly
the distinct states of the table (`Session_large.cfg` in 18 min 10 s on a busier machine).

The rows marked GitHub, and every model of `broken/`, were run on 2026-12-04 by `tlc.yml` (run
47302230131) on `ubuntu-latest` runners: 4 cores, 16 GB, Temurin 21, 4 workers, the same TLC
2.19. In that run `Transfer.cfg` (8 min 47 s), `Transfer_large.cfg` (29 min 40 s) and
`Transfer_gifts.cfg` found exactly the distinct states and the depth of the table: the
specification of three participants is the one of two keys, state for state, when `NParts = 2`.
The models of three participants have no gift (gifts only touch A and B, which the models of two
keys cover) and no symmetry over the keys, whose deltas differ.
`Transfer_three_large.cfg` did not finish: the job stops TLC at 4 h 40 min (`TLC_LIMIT`), one hour
before GitHub's limit of the job, and it had then explored 338,690,301 distinct states to depth 27
with no violation. Two transactions over three keys and no symmetry outgrow a runner of 16 GB; it
is a bounded check, not a proof, and the models of one transaction over three keys are the ones
that pass.
`Session_decided_late.cfg` did not finish either: stopped at the same limit after 399,940,603
distinct states to depth 42, with no violation. `Session_decided.cfg`, the same model without the
late writes, passes in full.
The last six rows, and the `TransferRelease` rows of the broken variants, are from run
47819724512 of `tlc.yml` on 2026-12-07, on the same runners. `Session_decided.cfg` has no row
before it: its configuration was added with the release as the session code makes it
(2026-12-01) and not run until then. The other session rows were measured before that change
of the specification and were not run again here, so their counts are not comparable with it.
`Session_live.cfg` has no symmetry and no state constraint, so its temporal check is sound. Run
without fairness (`SPECIFICATION Spec`), the same model violates `EventuallyLoads`, as it should.

## Holes found, and the fixes

Each was first met as a counter-example or seen while modelling the design, then kept as a broken
variant so that TLC shows it on demand.

### 1. A renewal that releases by itself leaves value free to move on the holder

*Design 6.2: write 2 removes the owner when the stored release request targets this session.*
The holder learns of the release only from the reply. Between the moment the write lands and the
moment the reply is handled, the record has no owner, another server can acquire it at once, and
the former holder still passes `canMoveValue`: its lease is recent and its last outcome is `Saved`.
A value handed over in memory in that window is in neither record's saved state.

Trace (`broken/Session_ReleaseInRenewal.cfg`, 10 states): s1 holds with an open lease; s2 starts
to load; s1 sends a renewal; s2's write 1 lands and writes the request; s1's renewal lands, sees
the request and releases. `LeaseImpliesHolder` fails: s1 passes the lease check and the record has
no owner.

Fix in the specification: the transform does not release on its own. A renewal that reads a
request reports it; the holder stops value moving (`Releasing`), then sends the save that releases.
It is still one write that saves and releases (P4), at the cost of one more call.

Alternative, also checked (`Session_altfix.cfg`): keep the release inside the renewal, and refuse
moves of value while a write 2 of the session is in flight or its reply is not handled yet.

### 2. A lease granted on "an earlier attempt landed" can outlive the taker's wait

*Design 6.1, row "owner is this session", with 7.3: `leaseStart` is the time read before the call
that answered `Acquired`.* When the first attempt of write 1 landed and raised, the retry finds its
own session and answers `Acquired`. The time read before the retry is later than the time the
record was really taken. A taker that observed the new holder right after the first attempt
landed counts `Lease + Margin` from there, and can take over while the lease counted from the retry
is still open.

Trace (`broken/Session_AdoptWithLease.cfg`, 16 states): s1's claim lands, the reply is lost; s2
observes s1 as holder; two ticks pass; s1 retries and adopts with a fresh lease; s2's takeover is
due and lands. `LeaseImpliesHolder` fails.

Fix in the specification: a session adopted that way starts with no lease and earns it with its
first confirmed write. Equivalent in the design: keep the time read before the first attempt made
with this session id, and start the lease there.

### 3. A late copy of an old write

A call that raised can land after a later write of the same session. Without a guard, an old save
puts older data back, and an old renewal puts `renewCount` back to a value a taker has already
observed, which lets it take over a live holder. The design has the guard (the revision check of
6.2, from KeepBlox); the specification confirms it is needed
(`broken/Session_NoRevisionGuard.cfg`), and the same late copy is why the epoch has to be checked
and not only the owner (`broken/Session_NoEpochCheck.cfg`). The bench plays the same late copy
(fault `lateCommit`, story `lateOldSave`) and catches the code without the guard.

### 4. The coordinator must not report from the decision key

*Design 11.4, step 3: the `Pending` settles when the decision is read.* Once a marker may be
removed, an absent decision key is ambiguous, and a decision that lands late on an absent key
creates a marker again. The coordinator that reads it reports the wrong outcome.

Trace TLC found on `Transfer.cfg` before the fix (24 states): a lifter that met the first prepared
participant sends an abort, which stays in flight; the coordinator's commit lands and its reply is
lost; other servers resolve both participants (applied), acknowledge, and the marker is removed;
the late abort lands on the absent key; the coordinator's retry reads `abort` and reports a failed
trade that is applied on both keys.

The mirror needs no late message, only a slow coordinator
(`broken/Transfer_ReportFromMarker.cfg`, 22 states): one participant is prepared, another server
lifts it (abort written, future state dropped, acknowledged); the coordinator, which has not
looked again, prepares the second participant and sends its commit; the second participant is
lifted too and the marker is removed; the commit lands on the absent key and creates `commit`. The
coordinator reports a trade that both keys dropped. In the design this is a coordinator that
freezes between its prepares and its decision while both records are taken over.

In every such trace the keys stay consistent with each other (`AllOrNothing` and `Conservation`
hold); only the report is wrong.

Fix in the specification: the decision the coordinator reads is used only as the argument of its
own resolve. The report comes from what that resolve finds in the participant: the pending
transaction it resolved itself, or the outcome already kept in the key. In the design: settle the
`Pending` after the clean writes, as `done` or `failed` when each of them was `Saved` with the
`tx` still there or found the outcome recorded under the transaction id, and as `unresolved`
otherwise. Checking `canMoveValue` again for every participant just before the decision narrows the
window and costs nothing.

With that fix, removing an abort marker on acknowledgements, as the design does, is safe in the
model.

### 5. A participant must remember the outcome of a transaction

A copy of a prepare that lands after the participant applied the transaction, while the commit
marker is still there, stores a future state computed from the new value, and the next reader
applies it a second time (`broken/Transfer_PrepareIgnoresOutcome.cfg`). The specification refuses
a prepare for a transaction id the key holds an outcome for. The design's revision check on write
2 gives the same refusal as long as every prepare is an owned write; the outcome kept in the key
is also what fix 4 reads.

### 6. Deposits must follow the sequence

With one number per pair in `applied`, an entry deposited before an earlier one is credited, the
number moves past the earlier entry, and that entry is then refused as already applied: value is
lost (`broken/Transfer_DepositOutOfOrder.cfg`). The design says "one entry at a time, in order";
the specification makes the condition exact: an entry is sent only when every earlier entry of
the outbox was confirmed delivered, by the sender and by the sweeper alike.

### 7. A late claim must not take a released record

Found by the bench, not by TLC: `soupSwarm` seed 6 of the 40-seed sweep (GitHub run 48784837712)
breached P1 with a lock taken outside a load. A load's first claim raises and stays on its way;
the retry takes the record; the player plays and leaves, and the release lands; then the first
claim lands, finds the record free, and takes it for a session that is over. Nobody serves the
record, and the next load waits for that lease as for a takeover. No value is at risk: the session
is gone, and a late copy of one of its saves carries the old epoch. The model already let a claim
land late (`LateLand`), but none of its properties looked at a lock nobody holds: they are about
writes and leases, and `EventuallyLoads` tolerates the wait. `NoGhostLock` states it.

The fix: the claim carries the epoch of the fresh read it was decided on, and takes the record
only in that epoch. The first run of the fixed model still failed on a second path: a claim that
landed with its reply lost, a retry decided on a read that already showed the record as the
server's, that retry late, the session adopted by a third claim, released, and the late retry
then took the record in the very epoch it had read. The code sends nothing on such a read (the
transform adopts the record on the read itself), so the model now does the same (`ReadAdopt`).
`broken/Session_LateClaimTakes.cfg` drops the check and fails in 13 states. The bench story is
`lateAcquire`.

The claim's epoch grows the state space: `Session.cfg` went from 552,070 to 1,738,358 distinct
states (2026-12-11, 2 workers, Temurin 25). That day every session model of `broken/` failed on
the invariant it names, with other counts than the table below (`Session_AdoptWithLease` now in
27,268 states, trace 14, since `ReadAdopt` reaches the adoption sooner), and the model of
`broken/Session_LateClaimTakes.cfg` with `Bug = "none"` passed (5,253,723 states, depth 43). The
other session rows of "Results" predate the change and are to be run again.

## Broken variants

Every variant below must fail, and does. "States" is the number of distinct states when TLC
stopped; it moves a little from run to run because the search is parallel.

| Model in `broken/` | What is broken | Violated | States | Trace |
|---|---|---|---|---|
| `Session_WallClock` | The taker steals on a date compared between servers (the comparison can succeed at any time). | `LeaseImpliesHolder` | 5,590 | 11 |
| `Session_AbsentLockIsOurs` | A write is accepted when the lock is absent (stolen, released, then written by the former holder). | `OwnedWritesByOwner` | 2,727 | 10 |
| `Session_NoEpochCheck` | A write checks the owner and not the epoch. | `OwnedWritesByOwner` | 45,349 | 14 |
| `Session_NoRevisionGuard` | A late copy of an old write is accepted. | `DataNeverRegresses` | 4,750 | 11 |
| `Session_LeaseFromReply` | The lease starts when the reply arrives, not before the send. | `LeaseImpliesHolder` | 19,717 | 13 |
| `Session_TakerTimerFromSend` | The taker's wait starts before its call is sent, not when the reply arrives. | `LeaseImpliesHolder` | 20,855 | 14 |
| `Session_MarginTooSmall` | `Margin = 0` with a drift ratio of 2. | `LeaseImpliesHolder` | 27,646 | 13 |
| `Session_FrozenClockStops` | The local clock stops while the server is frozen. | `LeaseImpliesHolder` | 32,907 | 14 |
| `Session_ExitWhileReleasing` | Value may leave after the release was sent. | `LeaseImpliesHolder` | 349 | 8 |
| `Session_ReleaseInRenewal` | Hole 1: the renewal releases by itself. | `LeaseImpliesHolder` | 2,549 | 10 |
| `Session_AdoptWithLease` | Hole 2: a fresh lease on "an earlier attempt landed". | `LeaseImpliesHolder` | 99,059 | 16 |
| `Session_TeleportCancelBlind` | A teleport whose write has an unknown outcome is cancelled and the holder serves on, lease kept. | `LeaseImpliesHolder` | 1,706 | 8 |
| `Session_LateClaimTakes` | Hole 7: a claim takes a free record in any epoch, so a late one locks it for a session already over. | `NoGhostLock` | 21,064 | 13 |
| `Transfer_CreditBeforeDebit` | A deposit is sent before the debit is durable. | `DebitBeforeCredit` | 26 | 3 |
| `Transfer_AckBeforeConfirm` | The source drops its entry before a deposit is confirmed. | `Conservation` | 7 | 3 |
| `Transfer_ForgetApplied` | The target does not remember what it credited. | `AtMostOnce` | 34 | 8 |
| `Transfer_DepositOutOfOrder` | Hole 6: an entry is deposited before an earlier one. | `Conservation` | 234 | 6 |
| `Transfer_MergeDuringPending` | The owner credits a gift while a future state is stored. | `Conservation` | 31,645 | 13 |
| `Transfer_CommitBeforeAllPrepared` | The commit is asked for before every prepare is confirmed. | `AllOrNothing` | 2,696 | 9 |
| `Transfer_LiftWithoutAbort` | A lifter drops an undecided future state without writing the abort (Silo's flaw). | `AllOrNothing` | 19,085 | 13 |
| `Transfer_RemoveBeforeAcks` | The marker is removed before every acknowledgement. | `AllOrNothing` | 56,430 | 15 |
| `Transfer_PrepareIgnoresOutcome` | Hole 5: a late prepare is accepted after the outcome. | `AtMostOnce` | 49,086 | 15 |
| `Transfer_ReportFromMarker` | Hole 4: the coordinator reports what it read in the decision key. | `ReportMatchesKeys` | 190,515 | 22 |
| `Transfer_StepsSavedWithoutOutcome` | Resolve in memory: the steps reach a saved write that does not carry their outcome. | `AtMostOnce` | 31,424 | 14 |
| `Transfer_SavedCountsAsWritten` | Resolve in memory: a save answered with nothing written, its session gone, counts as the outcome recorded. | `AllOrNothing` | 305,721 | 19 |
| `Transfer_CommitOnMajority` | Three keys: the commit is asked for when more than half of the participants were prepared. | `AllOrNothing` | 4,225 | 11 |
| `Transfer_RemoveOnMajority` | Three keys: the marker is removed when more than half of the participants acknowledged. | `AllOrNothing` | 181,089 | 21 |
| `TransferRelease_AsBuilt` | The release as built: a try leaves with a reserved slice and lands without its collectors (the window of item 15). | `CollectorsKept` | 213 | 6 |
| `TransferRelease_ReadsWithoutAsking` | The releasing session reads the decision key, writes nothing, and takes an absent decision for an abort. | `AllOrNothing` | 40,310 | 15 |
| `TransferRelease_TakesAskedAbort` | The releasing session keeps the abort it asked for, not the decision the key answered. | `AllOrNothing` | 49,621 | 15 |
| `TransferRelease_StepsWithoutOutcome` | The release carries the steps of the commit its session read, and not their outcome. | `AtMostOnce` | 47,527 | 15 |
| `TransferRelease_RecordsNothing` | An owned write records no outcome where the prepare never landed (`KeyResolve` of `Transfer.tla`). | `Conservation` | 165,955 | 22 |

"Trace" is the number of states of the counter-example. `FrozenClockStops` is why the design's
`elapsedSince` takes the larger of two local durations for the holder and the smaller for the
taker: the lease is only as good as a clock that keeps counting through a freeze.

The four rows before the `TransferRelease` ones are from the run of `tlc.yml` on GitHub described
under "Results", the `TransferRelease` rows from run 47819724512 of 2026-12-07; the others are
from the first runs. The two majority variants are the correct protocol with two keys, since
more than half of two participants is both of them, and they fail with three: a coordinator that
commits with A and B prepared and C not (11 states), and a marker removed with C still prepared,
which a lifter then aborts (21 states). They are the bugs only the model of three participants can
show. No mutant of the module plays them yet; the places they would change are the prepare loop
and the `#cleaned == #run.holds` of `runTransaction`, and `acknowledgeTransform`.

Two more models in `broken/` are sanity checks, not variants: `Transfer_SanityTrade.cfg` and
`Transfer_SanityGift.cfg` state that a completed trade and a completed gift are unreachable. TLC
answers with a trace of each, which shows the passing models are not vacuous. Four more show that
the model of three participants reaches the interleavings that need three: a coordinator that
stops with two participants prepared and the third not (`Transfer_SanityThreeStop`, 7 states);
two aborts of lifters on their way with the coordinator's commit, every participant prepared
(`Transfer_SanityThreeLifters`, 12 states); a coordinator that stops after the resolve reached
one participant, the two others still prepared (`Transfer_SanityThreeResolve`, 14 states); a
prepare on its way to the third participant after the two others were resolved
(`Transfer_SanityThreeLatePrepare`, 13 states). Two show that the release model reaches its new
interleavings: a try of the release on its way with a commit its own session read in the
decision key (`TransferRelease_SanityReadCommit`, 12 states), and, as built, the steps of a
commit put in the memory of a session after its try left without them
(`TransferRelease_SanityLateSteps`, 12 states).

## Limits

- Small models: two or three servers, one record, a lease of three clock units; one or two
  transactions, up to three gifts, two or three keys, one or two copies of a message in flight.
  The library allows four participants by default (`maxParticipants`), and a game may set
  more; no model has four. Every transaction runs over every key: two transactions over
  different but overlapping sets of participants are not modelled.
- A lifter is not tied to the record it took over (see the abstractions of `Transfer.tla`).
- `TransferRelease.tla` has one transaction, and no clock: the bound of the wait of a release
  and the time its call to the decision key takes are not modelled, only their order. The
  refusal of steps at a load, which a collector's value written under steps still to come could
  cause, is not modelled. The session side of the proposal is the rule `ExitBeforeSnapshot` of
  `Session.tla`, a separate model: no model has both the record's lease and the decision key.
- The specifications do not cover the data format, migrations, quotas, the sweepers, shutdown, or
  anything about budgets and throttling.
- Liveness is checked for the session only, with a bounded number of faults.
- The link between these models and the Luau code is the bench: each broken variant here should
  exist as a mutation that a bench scenario catches. The transaction variants have theirs
  (`docs/transactions.md`); of the session variants, `Session_NoRevisionGuard` has one: the bench
  fault `lateCommit` plays the "raise and land later" of the platform, and the story `lateOldSave`
  breaches P4 and the conservation checks (T1, T2, T3, T5) when the revision check of
  `saveTransform` is removed
  (`docs/bench.md`, sert's point 5). The other session variants have none yet.
