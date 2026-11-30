# Transactions

The module under `src/modules/transactions`: what it guarantees, how a game uses it, what it asks
of the core, and how it is proved. The protocol is the one of [`design.md`](design.md), section
11.4, as the model checker left it ([`spec/Transfer.tla`](../spec/Transfer.tla),
[`spec/README.md`](../spec/README.md)); this page says what the code added to it and where it
stands. The requirement ids (T2, T6, E2, I1, P1) are those of
[`requirements.md`](requirements.md).

## What a game writes

```luau
local transactions = createTransactions(playerData.host, { decisions = decisionStore })

local trade = transactions.transact({
    transactions.step(sellerId, giveSword, { id = swordId }),
    transactions.step(buyerId, receiveSword, { id = swordId }),
    transactions.step(buyerId, payCoins, { id = tradeId, amount = 50 }),
    transactions.step(sellerId, receiveCoins, { id = tradeId, amount = 50 }),
})
trade.settled(function(result)
    -- { ok = true }: every record holds the trade, durably
    -- { ok = false, reason = "Aborted" }: no record holds it, and none ever will
    -- { ok = false, reason = "Unresolved" }: the records cannot say yet
end)
```

- A **step** is a named operation of the game on one record. All the steps happen, in every
  record, or none does.
- `transact` never yields. What can be refused with nothing written is refused at once, with the
  reason of the refusal: `NotLoaded`, `Frozen`, `Busy`, `Closing`, the reason of a closed switch,
  the refusal of an operation (`Refused` with its detail), `Invalid`.
- In version 1 **every record of a transaction is held by the server that runs it** (requirement
  T2). Value that must cross servers goes through the inbox.
- `transactions.outcome(id, ids)` reads what the records of a transaction hold about it:
  `"applied"`, `"aborted"`, or nil while none says. It is how a transaction that settled as
  `unresolved` is settled later.
- `transactions.busy(id, slice)` says whether a transaction reserves a slice of a held record, for
  an interface that greys out a button.
- `sweepTransactions(ports, ids)` is the tool side of requirement T6: it is given decision keys and
  clears them through short sessions.

## The protocol, as built

One zone, `meta.tx`, in each record: the pending transaction of the record, if any, and the
outcomes of its last transactions. One decision key per transaction, in a store of its own.

| Step | What happens | File |
|---|---|---|
| 0. Local | Every participant is held, its exits open, with no transaction, and its steps are accepted on its memory in a **trial** that changes nothing (`host.steps`, `"trial"`). The slices the steps touch are reserved: from here to the resolution nothing else changes them. | `startTransaction` |
| 1. Prepare | For each participant in turn: the next write of its session is asked to store the future state beside the data, and that write is sent. Prepared means: a saved write, after which the key holds the pending state. | `prepareParticipant`, `mergeTransaction` |
| 2. Decide | Commit only when every prepare was saved and every participant is still held with its exits open, the switch on, no shutdown, and the abort timeout not passed; abort otherwise. One compare and set on the decision key; a key that holds a decision keeps it. | `commitRefusal`, `awaitDecision`, `decide`, `decideTransform` |
| 3. Resolve | The decision read is the argument of the resolve of each participant. In memory, for every participant in one step: committed applies the steps as decided (`host.steps`, `"decided"`), all or nothing, and asks the next write to record `applied`; aborted asks it to record `aborted`. Then one write per participant, which removes the pending state and records the outcome. | `resolveInMemory`, `applyDecision`, `resolveParticipant`, `mergeTransaction` |
| 4. Report | From what the resolve writes found or recorded in the participants: `done` when every one was saved with `applied`, `failed` when every one was saved with `aborted`, `unresolved` otherwise. | `settleSave`, `runTransaction` |
| 5. Finish | The decision key is removed when the coordinator saw every participant resolved; a participant resolved by anyone else is acknowledged in the key, and whoever completes the set removes it. | `finishDecision`, `acknowledgeTransform` |
| Load | A server that acquires a record with a pending state asks the decision key for the **abort first**, resolves the record with what the key answers, and only then lets the load finish. | `resolveLoad` |
| Sweep | For a decision key nobody finished: each participant not acknowledged is taken through a short session by the normal load, then acknowledged; the key goes when all are. | `sweepTransaction` |

## What is guaranteed, and by what

| Guarantee | Kept by |
|---|---|
| All or nothing (T2) | The data of a participant changes in one write only: the one that removes its pending state and records `applied`. That write is asked for only with a `committed` decision in hand, and `committed` is asked for only when every prepare was saved. |
| An abort has nothing to undo (T2) | A prepare never touches the data: the steps are run as a trial, and the future state is stored beside the current one. |
| An undecided transaction never commits behind a lifted lock (T2) | `resolveLoad` asks for the abort in the decision key before it does anything with the record, and resolves with what the key answers, never with what it asked. |
| A decision is made once (T2) | `decideTransform` keeps what the key holds. The value is written again instead of cancelling the write, so the answer is the one the key held at the commit, never a cached one (P7). |
| The key outlives every prepared participant (T2) | `finishDecision` removes it only when the caller saw every participant resolved by a saved write, or when the acknowledgements in the key are complete. `sweepTransaction` acknowledges a record only from inside a session that found no pending state for the transaction. |
| A retry, or a late copy, applies at most once (E2) | `mergeTransaction` refuses a prepare for a transaction the key holds an outcome of; `resolveInMemory` applies the steps once per hold; a resolve asked again finds the outcome recorded and changes nothing. The revision check of write 2 refuses late copies before any of this. |
| The result is what the keys hold (T2, A6) | `settleSave` reads the outcome from what a saved write of the participant left in its key: the zone its transform saw merged with its snapshot when the call wrote, the zone it saw and nothing else when the core answered `Saved` without writing (`SaveContext.written`). The decision the coordinator read is never reported. |
| One transaction at a time per record (T2) | `startTransaction` refuses `Busy` while a hold or a stored pending state exists; `mergeTransaction` refuses a prepare while another is pending. |
| A committed step is still accepted at the resolve (T2) | `changeBlocked` answers `Busy` for the reserved slices of a held record until a saved write resolved the transaction: no update, no operation and no `beforeSave` collector changes them, whether or not value leaves. The steps are then applied as decided, so no plug-in that closes the exits meanwhile (a read-only switch) stops them. The other slices keep working. |
| A pending state is never dropped unresolved (T2) | `mergeTransaction` puts back a stored pending state exactly as the key held it, also one this build cannot read; `resolveLoad` then fails the load, so a record is never served, or written over, with the lock of a transaction lifted and no abort in its decision key. |
| A credit made meanwhile is kept (T1, T3) | A credit to a reserved slice is refused with `Busy` until the resolution: an operation of the game tries again, a transfer waits in the inbox, which counts `Busy` among the refusals that pass. And the future state is the list of steps, applied by name to the slices as they are at the resolve, not a value that would replace them. |
| Only the holder writes (P1) | Every write of a participant is a write 2 of the session that holds it. The module never writes a record it does not hold; the decision key is the only thing it writes elsewhere. |
| Nothing stays hanging (T6) | The abort timeout before the decision; `resolveLoad` at the next load of each record; `sweepTransactions` for the keys that are left. |

## What the module asks of the core

It knows the core only through `PlayerDataTypes.Host`, the plug-in interface of design 11.1, and
uses the types the core defines (`Session`, `SaveContext`, `Plugin`, `Pending`, `Step`...);
`TransactionTypes` keeps what is the module's own. Three members of the interface were added for
it, and are in the core with their specs:

| In the core | Why the module needs it |
|---|---|
| `host.steps(session, steps, mode, counterpart)`: named operations on the memory of one session, all or nothing, with the slices touched. `"trial"` keeps nothing; `"decided"` keeps the steps without asking the plug-ins whether value may leave. | Step 0 must know that the steps are accepted without changing memory, and a participant with several steps must not be resolved in part. At the resolve of a committed transaction the exit was decided at the prepare: a switch closed since must not leave one side applied alone. |
| `Plugin.changeBlocked(session, slice)`, asked by every update, every operation and every `beforeSave` collector; `host.supports(hook)`. | A reservation that only stopped value exits let ordinary game code make a committed step refuse (an item marked as dropped): one side of the trade applied alone, and every later load of the other record failing. **The module refuses a core that does not ask the hook** (`createTransactions` raises). |
| `SaveContext.written`: whether the call that answered `Saved` wrote the record. | The core answers `Saved` without writing when the key already held this revision or a release of this session. The snapshot of such a call is in no key because of it. |

One thing is still missing: **a removal in the data store port**, and a name for the decision
store from the naming function (N3). A decision key is removed once every participant is
resolved, so the module takes a `DecisionStore` (`update`, `remove`, `read`) from the game instead
of the port.

## What this adds to the design

Proposals for [`design.md`](design.md), section 11.4; none changes a guarantee of the
requirements.

1. **The future state is the steps, not the values.** `meta.tx.pending` holds, for its record, the
   named steps and the slices they reserve. The plug-in interface gives a module no way to set a
   slice, and a stored value would erase a credit merged into a reserved slice before the
   decision: the hole of `broken/Transfer_MergeDuringPending`. The design closed it by reserving
   the slice for every change; the code does that too (`changeBlocked`), for another reason: the
   steps must still be accepted at the resolve.
2. **One zone.** `meta.tx = { pending, resolved, count }` instead of `meta.tx` and
   `meta.resolved`: a merge is given one zone, and the refusal of a prepare needs the pending
   state and the outcomes together.
3. **The resolution goes through memory.** A merge cannot write `data`. The module applies the
   steps in the memory of the session and asks the next write to record `applied`, with no wait
   between the two, so the snapshot of one write carries both; `settleSave` then reads what that
   write left in the key.
4. **A prepare that was never sent needs no resolve write.** The coordinator stops at the first
   refused prepare; the participants after it are released with nothing written.
5. **A coordinator that could not reach the decision store** settles `unresolved`, keeps its
   records reserved, and asks again every ten seconds while it holds one of them; past the abort
   timeout it asks for the abort.
6. **The decision is written again when it is already there**, instead of cancelling the write
   (P7).
7. **`transactions.outcome`** answers from the first record that holds an outcome. One is enough:
   by `AllOrNothing` a transaction that one participant applied is applied by every other or still
   stored there under its commit decision, and one that a participant aborted is applied by none.
   The `Pending` itself keeps the stricter rule of the design, every participant.
8. **The sweep** is a function given the keys to clear and the ports of a tool
   (`sweepTransactions`); listing the keys older than `TX_SWEEP_SECONDS` is the tool's part.
9. **A pending state this build cannot read stops the record.** `readZone` hands it back as it
   is (`foreign`), every write carries it through untouched, no other transaction takes its place,
   and the load fails with a count and a warning. A build that reads it resolves it. The design
   had no rule for a value of `meta.tx` that is not a transaction.
10. **A hold is in one phase** (`reserved`, `prepared`, `decided`, `applying`, `asked`,
    `resolved`), and leaves `applying` whatever the host does: steps that throw are a refusal,
    counted once (`transactions.stuck`), and the reservation stays.
11. **Nothing is asked of a session whose release is under way.** Once a release landed, every
    later save of that session answers `Saved` without writing. The coordinator prepares and
    resolves a record only through the session that serves it (`sessionOf`), and leaves any other
    to its next owner.
12. **The decision key and erasure (N6).** A decision holds the names of its records and no game
    data, and lives until its acknowledgements, as requirement N6 of version 6 expects.

Not built: the per-player rate limit of E6 (it will answer through `allow`), and a two-server
transaction (out of version 1).

## Proof

### Specs

`src/modules/transactions/*.spec.luau`, 74 tests, in two kinds.

On the simulated world of the bench, with servers on the core: a trade from end to end; the data
untouched and the slices reserved until the decision, for a credit and for a change that moves no
value as for a debit; every refusal of step 0; a prepare that fails, and one that lands and
raises; a coordinator that dies after its prepares, and one that dies at its commit; a resolve
that is not saved; a decision store that cannot be reached, for a while and past the abort
timeout; a load that cannot decide; an acquisition with no lease yet; the switch and the
shutdown; a read-only switch turned on after the commit, on the coordinator and on the server
that loads the record next; the sweep, with dead and with live holders.

On one server of a memory world (`createTransactionBench`), where a spec calls one function with
a state it made: the pure functions (`mergeTransaction`, `decideTransform`,
`acknowledgeTransform`, `groupSteps`) value by value; `settleSave` given a save that did not
write; steps that throw; a pending state no build here can read, from the merge to the load; the
second resolve of a load whose session ended; a core that lacks the hook; `sweepTransaction` on
ports whose session still holds the pending state; and each check that another check backs,
alone (what a releasing session is asked, the two checks of a prepare, the read `outcomeOf` does
not make).

The core's side is in `src/core`: `trySteps.spec` (the trial, the decided steps, the lease),
`changeRefusal.spec` (a reserved slice against an update, an operation, a collector) and
`saveSession.spec` (`written`).

### Scenarios

`bench/transactions`, run with `lune run transactions`. A trade is an item against coins between
two players of one server. Every scenario runs with two libraries on the same host: `ours`, and
`naive`, a transaction made of one write per record, with whole future values and no decision.

| Scenario | For | Plays | Story |
|---|---|---|---|
| `transactionInterleaved` | T2, P1 | `CommitBeforeAllPrepared`, `LiftWithoutAbort` | A trade while, at the write the seed picks (prepares, decision, resolves, removal), the server crashes or freezes, another server writes one of the keys, or a participant leaves for another server |
| `sameItemTwoTrades` | T2, I1, E2 | | One seller trades the same sword with two buyers, at once or a moment apart, with writes that fail or land and raise, and sometimes a crash |
| `frozenCoordinator` | T2, A6, P1 | `ReportFromMarker`, `LiftWithoutAbort` | The coordinator freezes after its first or second prepare, sometimes with its decision already on its way and held there; another server takes the records over and lifts them; the coordinator wakes up and its decision lands |
| `latePrepare` | T2, E2, P1 | `PrepareIgnoresOutcome` | The writes that prepare a participant are held on their way for a minute or two; another server takes that record and its player trades there; the prepares then land |
| `absentParticipant` | T2, T6 | `RemoveBeforeAcks`, `CommitBeforeAllPrepared` | The coordinator crashes at the write the seed picks; one participant comes back at once elsewhere, the other hours later |
| `orphanSweep` | T6, T2 | `RemoveBeforeAcks` | Three trades, a crash at the write the seed picks, nobody comes back; the sweep is given the decision keys that are left |
| `prepareFails` | T2, E2 | `CommitBeforeAllPrepared` | The writes to the second participant fail, or land and raise, after the first is prepared; most of the time the server then crashes |
| `creditDuringPending` | T2, T1 | `MergeDuringPending` | Between the prepares and the decision of a trade, held there by a slow write, a gift and earned coins are sent to a slice the trade reserves: the earning is refused, the gift waits in the inbox and is credited after the trade |
| `tradeSoup` | several | | Fifteen minutes of everything on three servers and eight players: trades, gifts, changes of server, failing writes in either store, a freeze, a crash |

Every broken variant of [`spec/broken`](../spec/broken) that concerns the transaction has its
scenario, which the naive transaction fails and the module passes
(`bench/transactions/tradeScenarios.spec.luau`):

| Broken variant | Scenario | How the story reaches it |
|---|---|---|
| `Transfer_CommitBeforeAllPrepared` | `prepareFails` | The writes of the second participant fail or land and raise after the first is prepared. |
| `Transfer_LiftWithoutAbort` | `frozenCoordinator` | The coordinator freezes after a prepare, another server takes the record and lifts it, the coordinator wakes up. |
| `Transfer_RemoveBeforeAcks` | `absentParticipant` | One participant is resolved at once, the other hours later: the decision must still be there. |
| `Transfer_PrepareIgnoresOutcome` | `latePrepare` | The prepares are held on their way and land after their record moved on. On the core it is the epoch and the revision of write 2 that refuse them; the refusal by the recorded outcome is proved by the specs of `mergeTransaction` and by its mutant. |
| `Transfer_ReportFromMarker` | `frozenCoordinator` | The decision of the frozen coordinator is held on its way and lands after both records were lifted and the key removed. |
| `Transfer_MergeDuringPending` | `creditDuringPending` | A gift and earned coins are sent to a reserved slice between the prepares and the decision. |

### Checks

`checkTrades`, on what the keys hold once every record was loaded again and the sweep ran, and on
what was seen on the way:

| Id | Check |
|---|---|
| T2 | A trade is paid by the buyer and received by the seller, or neither. A trade reported `done` is in the keys, one reported `failed` is not, and `outcome` agrees with the keys. A commit decision is still there while a participant holds the future state (`absentParticipant`). |
| E2 | No side of a trade is applied twice. |
| T1, I1 | The coins and the unique items across the records, with the gifts of the same run: no credit without its debit, no item in two places or in none (the checks of the transfer scenarios; a lost gift shows as T3). |
| P1 | Every committed write that changes the data of a record comes from the server that held it in the value it replaced, and no epoch goes down (`watchOwners`). |
| T6 | At rest no record holds a pending state and no decision key is left. In `orphanSweep`, none is left after one sweep. |
| CHECK | No thread threw; the module counted no conflict and no transaction it could not apply; the run came to rest. |

### On which host

The core of the library. A trade node is the node of the transfer scenarios (`bench/transfers`):
`createPlayerData` over the fake data stores of the bench (conflicts, the read cache, calls that
raise after landing, calls held on their way), with the inbox and the dropped items beside the
transactions, registered on the same host as a game registers them. Nothing stands in for the
session protocol any more: the lease, the release request, the takeover of a holder that stays
still and the shutdown are the core's.

Two things changed in the bench when it left the stand-in host, and both say something about a
real game:

- **The sweep does not open a record a live server holds.** The load of the core asks the holder
  for its record, and a live holder gives it: a tool that swept through the plain load would take
  records away from servers with players on them. The `open` of the bench reads the key first,
  watches a holder for a whole lease, and loads only a record whose holder did not renew
  (`openSweepSession`). A real tool must do the same.
- **`latePrepare` holds every write of the coordinator to its participant**, not one. The core
  gives a slow call up after its time limit and saves again, so one slow write was followed by a
  fast one that landed, and the naive transaction got through all forty seeds.

### Results

Forty seeds of each scenario, with each library, on the core (`lune run transactions -- sweep
--seeds 40 --library both`, run on the final code).

| Scenario | Module: seeds breached | Trades | Done | Failed | Unresolved | Never told | Naive: seeds breached |
|---|---|---|---|---|---|---|---|
| `transactionInterleaved` | 0 of 40 | 40 | 20 | 1 | 12 | 7 | 5 |
| `sameItemTwoTrades` | 0 of 40 | 105 | 27 | 62 | 4 | 12 | 23 |
| `frozenCoordinator` | 0 of 40 | 40 | 0 | 0 | 40 | 0 | 21 |
| `latePrepare` | 0 of 40 | 80 | 40 | 0 | 40 | 0 | 30 |
| `absentParticipant` | 0 of 40 | 40 | 8 | 0 | 0 | 32 | 6 |
| `orphanSweep` | 0 of 40 | 102 | 25 | 0 | 0 | 77 | 8 |
| `prepareFails` | 0 of 40 | 40 | 0 | 0 | 37 | 3 | 28 |
| `creditDuringPending` | 0 of 40 | 40 | 40 | 0 | 0 | 0 | 40 |
| `tradeSoup` | 0 of 40 | 2,161 | 1,349 | 706 | 106 | 0 | 3 |

**No violation of T2, T1, I1, E2, P1 or T6 in 360 runs of the module on the core**, 2,688 trades.
The naive transaction is caught in every scenario, on T2, I1, T1 and the lost gift (T3). "Failed"
counts the trades refused at once (`Refused` 542, `Busy` 99, `NotLoaded` 69, `Frozen` 24) with the
35 aborted. "Never told" is a trade whose server stopped before it could answer. "Unresolved" is
high where the story takes the records away from the coordinator: it then cannot say, and says
so.

Over those runs the module started 1,914 transactions, committed 1,509 and aborted 35 as their
coordinator; 254 records were resolved at their load by another server; 1,755 decision keys were
removed by the servers themselves and the rest by the sweep of the rest phase; a call to the
decision store ran out of tries 90 times. No run counted a transaction it could not apply
(`transactions.stuck`), a conflict, or a pending state it could not read.

How often `frozenCoordinator` reaches the trace of `Transfer_ReportFromMarker` (the decision of
the frozen coordinator landing on a key already removed) was measured on the stand-in host, 13
seeds of 40; it was not measured again on the core.

### Reviews

An independent reading of the first version against the model found no way to break all or
nothing or at most once, and two defects, fixed then: a session whose release already landed
answers `Saved` to every later save without writing, and a participant resolved by its own
periodic save while the coordinator was writing another one was neither counted nor acknowledged.

A second review, of the module as it stood on the stand-in host, asked for what this version
holds: the refusal of every change of a reserved slice and the steps applied as decided (the
stuck path was reachable from ordinary game code, with one side of a trade applied alone and
every later load of the other record failing); `settleSave` believing only a save that wrote;
steps that throw; an unreadable pending state carried and not dropped; the sweep of a session
that still holds the pending state. Each has a spec that fails without it, and its mutants.

It found the four ways this code leaves the design (items 1, 2, 3 and 6 above) safe. One has a
cost: a decision written again instead of a cancelled write is one more write on its key for
every server that asks, so the per-key throttling of the service is to be watched in the trial
on the real service.

### Mutation

125 mutants of the module, each one changed place (`bench/transactions/mutants.luau`, applied by
`lune run mutate`), each followed by the specs of the module and of the scenarios under a time
limit and a memory limit. **All 125 are caught**, two of them by the memory limit (a mutant that
runs away). Every broken variant of the model has its mutants: `CommitBeforeAllPrepared` (2),
`LiftWithoutAbort` (5), `RemoveBeforeAcks` (10), `PrepareIgnoresOutcome` (1), `ReportFromMarker`
(4). `MergeDuringPending` has none: with the future state stored as steps there is no line to
break.

The first run on the stand-in host left 23 survivors, then 12 that were argued as invisible:
checks that back each other, fields of memory never read while a hold exists. The first run on
the core left 10 of the same kind. None is argued any more. One was a redundant condition of the
merge, which is gone; the nine others are now caught by specs that call the check alone, on a
state the spec makes: what a releasing session is asked (`isServing.spec`), the two checks of a
prepare and what an ask keeps of memory (`prepareParticipant.spec`), the ask a saved write drops
(`settleSave.spec`).

## Left to do

- A removal in the data store port of the core and the decision store behind the naming function
  (N3), so the module no longer takes a `DecisionStore` from the game.
- The tool that lists the decision keys older than `TX_SWEEP_SECONDS` and calls
  `sweepTransactions`, over Open Cloud, with an `open` that leaves live holders alone (see "On
  which host").
- The per-player limit of E6 behind `allow`.
- `beforeSave` collectors and reserved slices: a collector of a reserved slice is not called
  until the resolution. A reservation that lasts until the save that releases the record costs
  that slice what its collectors still held; whether the core should rather let the last collect
  through is a decision for the design.
- A trial on the real service: the decision key is the first value of the library written by a
  compare and set that several servers may race for.
