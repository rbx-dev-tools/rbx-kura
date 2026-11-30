# Transactions

The module under `src/modules/transactions`: what it guarantees, how a game uses it, what it asks
of the core, and how it is proved. The protocol is the one of [`design.md`](design.md), section
11.4, as the model checker left it ([`spec/Transfer.tla`](../spec/Transfer.tla),
[`spec/README.md`](../spec/README.md)); this page says what the code added to it and where it
stands. The requirement ids (T2, T6, E2, I1, P1) are those of
[`requirements.md`](requirements.md).

## What a game writes

```luau
local transactions = createTransactions(host, { decisions = decisionStore })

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
| 0. Local | Every participant is held, its exits open, with no transaction, and its steps are accepted on its memory in a **trial** that changes nothing. The slices the steps touch are reserved. | `startTransaction` |
| 1. Prepare | For each participant in turn: the next write of its session is asked to store the future state beside the data, and that write is sent. Prepared means: a saved write, after which the key holds the pending state. | `prepareParticipant`, `mergeTransaction` |
| 2. Decide | Commit only when every prepare was saved and every participant is still held with its exits open, the switch on, no shutdown, and the abort timeout not passed; abort otherwise. One compare and set on the decision key; a key that holds a decision keeps it. | `commitRefusal`, `awaitDecision`, `decide`, `decideTransform` |
| 3. Resolve | The decision read is the argument of the resolve of each participant. In memory, for every participant in one step: committed applies the steps, all or nothing, and asks the next write to record `applied`; aborted asks it to record `aborted`. Then one write per participant, which removes the pending state and records the outcome. | `resolveInMemory`, `resolveParticipant`, `mergeTransaction` |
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
| The result is what the keys hold (T2, A6) | `settleSave` reads the outcome from what a saved write of the participant left in its key. The decision the coordinator read is never reported. |
| One transaction at a time per record (T2) | `startTransaction` refuses `Busy` while a hold or a stored pending state exists; `mergeTransaction` refuses a prepare while another is pending. |
| Value does not leave a reserved slice (T2) | `exitBlocked` answers `Busy` for the reserved slices of a held record until a saved write resolved the transaction. The other slices keep working. |
| A credit made meanwhile is kept (T1, T3) | The future state is the list of steps, applied by name at the resolve to the slices as they are then, not a value that would replace them. |
| Only the holder writes (P1) | Every write of a participant is a write 2 of the session that holds it. The module never writes a record it does not hold; the decision key is the only thing it writes elsewhere. |
| Nothing stays hanging (T6) | The abort timeout before the decision; `resolveLoad` at the next load of each record; `sweepTransactions` for the keys that are left. |

## What the module asks of the core

It knows the core only through `TransactionTypes.Host`. Every member but one has the name and the
shape of the same member of the plug-in interface that the branch `core/plugins` gives the core
(`PlayerDataTypes.Host`): `register`, `recordOf`, `locate`, `sessionOf`, `isHeld`, `exitsOpen`,
`ended`, `zone`, `setZone`, `save`, `allow`, `closing`, and the hooks `merge`, `afterSave`,
`resolveOnLoad`, `exitBlocked`, `beforeClose`. Three things are missing there:

| Missing | Why the module needs it | Size in the core |
|---|---|---|
| `host.steps(session, steps, commit, counterpart)`: named operations on the memory of one session, all or nothing, with a **trial** when `commit` is false, and the slices touched. | Step 0 must know that the steps are accepted without changing memory, and a participant with several steps must not be resolved in part. `host.apply` runs one operation and always keeps it. | The core's `applySteps` is this function but for the trial: a flag that skips the commit. |
| A removal in the data store port. | A decision key is removed once every participant is resolved. The module takes a `DecisionStore` (`update`, `remove`, `read`) from the game instead of the port. | `RemoveAsync` in `ServiceTypes.DataStore`, and a name for the decision store from the naming function (N3). |
| A refusal of **any** change of a reserved slice. | `exitBlocked` only stops value exits. A change that moves no value (an item marked as dropped) can still make a step refuse at the resolve of a committed transaction. The module then keeps the transaction stored and reserved, counts it (`transactions.stuck`), warns, and tries again after every saved write: nothing is applied in part and nothing is lost, but the record waits for the game. | A hook next to `exitBlocked`, asked by `update` and by every operation. |

## What this adds to the design

Proposals for [`design.md`](design.md), section 11.4; none changes a guarantee of the
requirements.

1. **The future state is the steps, not the values.** `meta.tx.pending` holds, for its record, the
   named steps and the slices they reserve. The plug-in interface gives a module no way to set a
   slice, and a stored value would erase a credit merged into a reserved slice before the
   decision: the hole of `broken/Transfer_MergeDuringPending`, which the design closed by
   reserving the slice for every change and the code closes by construction.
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
9. **Nothing is asked of a session whose release is under way.** Once a release landed, every
   later save of that session answers `Saved` without writing. The coordinator prepares and
   resolves a record only through the session that serves it (`sessionOf`), and leaves any other
   to its next owner.
10. **The decision key and erasure (N6).** A decision holds the names of its records and no game
    data, and lives until its acknowledgements, as requirement N6 of version 6 expects.

Not built: the per-player rate limit of E6 (it will answer through `allow`), and a two-server
transaction (out of version 1).

## Proof

### Specs

`src/modules/transactions/*.spec.luau`, 52 tests. The pure functions (`mergeTransaction`,
`decideTransform`, `acknowledgeTransform`, `groupSteps`) are tested value by value. The protocol
is tested on the simulated world of the bench: a trade from end to end; the data untouched and the
slices reserved until the decision; every refusal of step 0; a prepare that fails, and one that
lands and raises; a coordinator that dies after its prepares, and one that dies at its commit; a
resolve that is not saved; a decision store that cannot be reached, for a while and past the abort
timeout; a load that cannot decide; an acquisition with no lease yet; the switch and the shutdown;
a committed step the game no longer accepts; the sweep, with dead and with live holders.

### Scenarios

`bench/transactions`, run with `lune run transactions`. A trade is an item against coins between
two players of one server. Every scenario runs with two libraries on the same host: `ours`, and
`naive`, a transaction made of one write per record, with whole future values and no decision.

| Scenario | For | Plays | Story |
|---|---|---|---|
| `transactionInterleaved` | T2, P1 | `CommitBeforeAllPrepared`, `LiftWithoutAbort` | A trade while, at the write the seed picks (prepares, decision, resolves, removal), the server crashes or freezes, another server writes one of the keys, or a participant leaves for another server |
| `sameItemTwoTrades` | T2, I1, E2 | | One seller trades the same sword with two buyers, at once or a moment apart, with writes that fail or land and raise, and sometimes a crash |
| `frozenCoordinator` | T2, A6, P1 | `ReportFromMarker`, `LiftWithoutAbort` | The coordinator freezes after its first or second prepare, sometimes with its decision already on its way and held there; another server takes the records over and lifts them; the coordinator wakes up and its decision lands |
| `latePrepare` | T2, E2, P1 | `PrepareIgnoresOutcome` | The write that prepares a participant is held on its way for a minute or two; another server takes that record and its player trades there; the prepare then lands |
| `absentParticipant` | T2, T6 | `RemoveBeforeAcks`, `CommitBeforeAllPrepared` | The coordinator crashes at the write the seed picks; one participant comes back at once elsewhere, the other hours later |
| `orphanSweep` | T6, T2 | `RemoveBeforeAcks` | Three trades, a crash at the write the seed picks, nobody comes back; the sweep is given the decision keys that are left |
| `prepareFails` | T2, E2 | `CommitBeforeAllPrepared` | The writes to the second participant fail, or land and raise, after the first is prepared; most of the time the server then crashes |
| `creditDuringPending` | T2, T1 | `MergeDuringPending` | Between the prepares and the decision of a trade, held there by a slow write, a gift and earned coins are credited to a slice the trade reserves |
| `tradeSoup` | several | | Fifteen minutes of everything on three servers and eight players: trades, gifts, changes of server, failing writes in either store, a freeze, a crash |

Every broken variant of [`spec/broken`](../spec/broken) that concerns the transaction has its
scenario, which the naive transaction fails and the module passes
(`bench/transactions/tradeScenarios.spec.luau`):

| Broken variant | Scenario | How the story reaches it |
|---|---|---|
| `Transfer_CommitBeforeAllPrepared` | `prepareFails` | The writes of the second participant fail or land and raise after the first is prepared. |
| `Transfer_LiftWithoutAbort` | `frozenCoordinator` | The coordinator freezes after a prepare, another server takes the record and lifts it, the coordinator wakes up. |
| `Transfer_RemoveBeforeAcks` | `absentParticipant` | One participant is resolved at once, the other hours later: the decision must still be there. |
| `Transfer_PrepareIgnoresOutcome` | `latePrepare` | A prepare is held on its way and lands after its record moved on. On this host it is the epoch and the revision of write 2 that refuse it; the refusal by the recorded outcome is proved by the specs of `mergeTransaction` and by its mutant. |
| `Transfer_ReportFromMarker` | `frozenCoordinator` | The decision of the frozen coordinator is held on its way and lands after both records were lifted and the key removed. |
| `Transfer_MergeDuringPending` | `creditDuringPending` | A gift and earned coins are credited to a reserved slice between the prepares and the decision. |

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

The stand-in host of `bench/standin`, as the transfer scenarios: the fake data stores of the
bench (conflicts, the read cache, calls that raise after landing, calls held on their way), with
a plain session protocol (epoch, revision, lease, takeover of a holder that stays still). The
plug-in interface was not on the main branch when this was built. The stand-in was given the two
things the module needs from a host that it did not have: `steps` (`standinSteps`), and the
`exitBlocked` of the plug-ins in its exit check (`standinExitRefusal`), with a session that holds
its record from the acquisition, as the core does. It has no shutdown and no release request, so
`beforeClose` is proved by a spec that calls it, and a participant only changes server by leaving
or by being taken over. The stories and the checks only see the stage: the day the core hosts
plug-ins on the main branch, `createTradeNode` takes the core instead.

### Results

Forty seeds of each scenario, with each library, on the stand-in host (`lune run transactions --
sweep --seeds 40 --library both`, run on the final code).

| Scenario | Module: seeds breached | Trades | Done | Failed | Unresolved | Never told | Naive: seeds breached |
|---|---|---|---|---|---|---|---|
| `transactionInterleaved` | 0 of 40 | 40 | 21 | 0 | 12 | 7 | 5 |
| `sameItemTwoTrades` | 0 of 40 | 106 | 26 | 63 | 4 | 13 | 23 |
| `frozenCoordinator` | 0 of 40 | 40 | 0 | 0 | 40 | 0 | 15 |
| `latePrepare` | 0 of 40 | 80 | 40 | 0 | 40 | 0 | 30 |
| `absentParticipant` | 0 of 40 | 40 | 8 | 0 | 0 | 32 | 6 |
| `orphanSweep` | 0 of 40 | 104 | 24 | 0 | 0 | 80 | 7 |
| `prepareFails` | 0 of 40 | 40 | 0 | 0 | 35 | 5 | 28 |
| `creditDuringPending` | 0 of 40 | 40 | 40 | 0 | 0 | 0 | 40 |
| `tradeSoup` | 0 of 40 | 2,163 | 1,345 | 719 | 99 | 0 | 2 |

**No violation of T2, T1, I1, E2, P1 or T6 in 360 runs of the module**, 2,653 trades. The naive
transaction is caught in every scenario, on T2, I1, T1 and the lost gift (T3). "Failed" counts the
trades refused at once (`Refused` 529, `NotLoaded` 114, `Busy` 77, `Frozen` 27) with the 35
aborted. "Never told" is a trade whose server stopped before it could answer. "Unresolved" is
high where the story takes the records away from the coordinator: it then cannot say, and says
so.

Over those runs the module started 1,906 transactions, committed 1,504 and aborted 35 as their
coordinator; 265 records were resolved at their load by another server; 1,745 decision keys were
removed by the servers themselves and the rest by the sweep of the rest phase; a call to the
decision store ran out of tries 88 times.

How often the stories reach what they are there for, measured on the 40 seeds of
`frozenCoordinator`: in all 40 another server wrote the abort before it lifted a record; in 7 the
commit of the frozen coordinator landed on a key that had been removed, and in 6 its abort did.
These 13 are the trace of `Transfer_ReportFromMarker`, and none reported a trade the keys do not
hold.

An independent reading of the code against the model found no way to break all or nothing or at
most once, and two defects, both fixed with a spec: a session whose release already landed
answers `Saved` to every later save without writing, so the coordinator now asks nothing of a
session that is not the one serving its record (`isServing`); and a participant resolved by its
own periodic save while the coordinator was writing another one was neither counted nor
acknowledged.

### Mutation

114 mutants of the module, each one changed line (`bench/transactions/mutants.luau`, applied by
`lune run mutate`), each followed by the specs of the module and of the scenarios under a time
limit and a memory limit. **102 are caught**; none looped. Every broken variant of the model has
its mutants, and all of them are caught: `CommitBeforeAllPrepared` (2), `LiftWithoutAbort` (2),
`RemoveBeforeAcks` (7), `PrepareIgnoresOutcome` (1), `ReportFromMarker` (3).
`MergeDuringPending` has none: with the future state stored as steps there is no line to break.

The first run left 23 survivors. Nine tests were added for them (the decision call tried again,
a frozen record at step 0, a lease that closes during the prepares, a resolution asked while a
save is on its way, a resolve write that fails during a load, a coordinator left with no record,
both records following in memory at once, a release under way, the merge given the key and not
memory). The 12 that remain change nothing a test can see, for these reasons:

| Mutants | Why nothing shows |
|---|---|
| `askWrite` keeps no `pending` in memory, or keeps an old `prepare`; `settleSave` never drops a `prepare` or a `resolve` that the key carries (4) | These fields of memory are read by step 0 only, and only when the record has no hold; while one of them is wrong the record has a hold. The merge reads the key, and a resolve goes before a prepare. |
| `prepareParticipant` accepts a save that is not `Saved`; or does not look at what the key then holds (2) | Each check backs the other: a save that was not saved leaves memory without the pending state, and a saved one that refused the prepare is told apart by the first. |
| `prepareParticipant`, `commitRefusal` do not ask whether the session still serves its record (2) | Three places ask it; without one, another refuses. Without all of them (the mutant of `isServing`) the spec of the release fails. |
| `startTransaction` does not look for a stored pending state (1) | A held record whose key holds a pending state always has a hold, which is looked for first. |
| `settleSave` does not report steps applied under an outcome `aborted` (1) | A detection of what the other rules make impossible. |
| `outcomeOf` reads the key of a record this server holds (1) | Same answer, one read more. |
| `sweepTransaction` acknowledges a record whatever its zone holds (1) | A session the sweep could open never holds the pending state: its load would have failed. |

## Left to do

- Wire the module to the core's host once `core/plugins` is merged: `host.steps`, the decision
  store behind the naming function, `RemoveAsync` in the port, then run the scenarios on the core's
  adapter.
- The refusal of every change of a reserved slice, in the core (see above).
- The per-player limit of E6 behind `allow`.
- The tool that lists the decision keys older than `TX_SWEEP_SECONDS` and calls
  `sweepTransactions`, over Open Cloud.
- A trial on the real service: the decision key is the first value of the library written by a
  compare and set that several servers may race for.
