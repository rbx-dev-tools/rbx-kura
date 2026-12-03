# Transactions

The module under `modules/transactions`: what it guarantees, how a game uses it, what it asks
of the core, and how it is proved. The protocol is the one of [`design.md`](design.md), section
11.4, as the model checker left it ([`spec/Transfer.tla`](../spec/Transfer.tla),
[`spec/README.md`](../spec/README.md)); this page says what the code added to it and where it
stands. The requirement ids (T2, T6, E2, I1, P1) are those of
[`requirements.md`](requirements.md).

## What a game writes

```luau
local transactions = createTransactions(store)

local trade = transactions.transact({
    transactions.step(sellerId, giveSword, { id = swordId }),
    transactions.step(buyerId, receiveSword, { id = swordId }),
    transactions.step(buyerId, payCoins, 50),
    transactions.step(sellerId, receiveCoins, 50),
})
trade.settled(function(result)
    -- { ok = true }: every record holds the trade, durably
    -- { ok = false, reason = "Aborted" }: no record holds it, and none ever will
    -- { ok = false, reason = "Unresolved" }: the records cannot say yet
end)
```

- A **step** is a named operation of the game on one record. All the steps happen, in every
  record, or none does. What a step is given is checked against what its operation takes, under
  both type solvers.
- The decisions go to a store the library keeps (design 11.4, "The built-in decision store"): a
  data store of the instance named by the naming function, `<storeName>.decisions`.
  `config.decisions` takes a store of the game's own instead.
- `transact` never yields. What can be refused with nothing written is refused at once, with the
  reason of the refusal: `NotLoaded`, `NotConfirmed`, `Busy`, `Closing`, what an `allow` hook of the game answers,
  the refusal of an operation (`Refused` with its detail), `Invalid`.
- In version 1 **every record of a transaction is held by the server that runs it** (requirement
  T2). Value that must cross servers goes through the inbox.
- `transactions.outcomeAsync(id, ids)` reads what the records of a transaction hold about it:
  `"applied"`, `"aborted"`, or nil while none says. It is how a transaction that settled as
  `unresolved` is settled later.
- `transactions.busy(id, slice)` says whether a transaction reserves a slice of a held record, for
  an interface that greys out a button: from step 0 until its steps are in memory, or its abort
  is known.
- `sweepTransactionsAsync(ports, ids)` is the tool side of requirement T6: it is given decision keys and
  clears them through short sessions.

## The protocol, as built

One zone, `meta.tx`, in each record: the pending transaction of the record, if any, and the
outcomes of its last transactions. One decision key per transaction, in a store of its own.

| Step | What happens | File |
|---|---|---|
| 0. Local | Every participant is held, its value free to move, with no transaction, and its steps are accepted on its memory in a **trial** that changes nothing (`host.steps`, `"trial"`). The slices the steps touch are reserved: from here until the steps are in memory, or the abort is known, nothing else changes them. | `startTransaction`, `reserves` |
| 1. Prepare | For each participant in turn: the next write of its session is asked to store the future state beside the data, and that write is sent. Prepared means: a saved write, after which the key holds the pending state. | `prepareParticipant`, `mergeTransaction` |
| 2. Decide | Commit only when every prepare was saved and every participant is still held with its value free to move, no shutdown, and the abort timeout not passed; abort otherwise. One compare and set on the decision key; a key that holds a decision keeps it. | `commitRefusal`, `awaitDecision`, `decide`, `decideTransform` |
| 3. Resolve | The decision read is the argument of the resolve of each participant. In memory, for every participant in one step: committed asks the next write to record `applied`, then applies the steps as decided (`host.steps`, `"decided"`, for the module's own plug-in), all or nothing, and takes the ask back if they are refused; aborted asks the next write to record `aborted`. The reservation ends there. Then one write per participant, which removes the pending state and records the outcome. A participant whose release began before the decision is asked nothing: the decision is noted, an abort frees its slices, and its next owner resolves it. | `resolveInMemory`, `applyDecision`, `resolveParticipant`, `mergeTransaction` |
| 4. Report | From what the resolve writes found or recorded in the participants: `done` when every one was saved with `applied`, `failed` when every one was saved with `aborted`, `unresolved` otherwise. | `settleSave`, `runTransaction` |
| 5. Finish | The decision key is removed when the coordinator saw every participant resolved; a participant resolved by anyone else is acknowledged in the key, and whoever completes the set removes it. | `finishDecision`, `acknowledgeTransform` |
| Load | A server that acquires a record with a pending state asks the decision key for the **abort first**, resolves the record with what the key answers, and only then lets the load finish. | `resolveLoad` |
| Sweep | For a decision key nobody finished: each participant not acknowledged is taken through a short session by the quiet load of the core, which resolves it as any load does, then acknowledged; the key goes when all are. | `sweepTransaction` |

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
| A committed step is still accepted at the resolve (T2) | `changeBlocked` answers `Busy` for the reserved slices of a held record until the steps are in memory: no update, no operation, no `beforeSave` collector and no listener of the steps changes them, whether or not value leaves. The steps are then applied as decided, so no plug-in that blocks moves of value meanwhile (a support hold) stops them. The other slices keep working. |
| The steps and their resolution are one write (E2) | `applyDecision` asks for the resolution before it runs the steps, and the core keeps every slice before it tells a listener: a snapshot taken while the steps run, by a listener that starts a save, holds all the steps and the ask. A key never holds the steps in its data with the transaction still pending, which its next owner would apply a second time. |
| Only the module runs decided steps (X1) | The core accepts `"decided"` for one registered plug-in and only on slices that plug-in reserves at that instant (`NotReserved` otherwise). `host` is public: without this, any game code moved value past a block of moves by asking. |
| What a collector holds is not lost to a trade (A5) | The reservation ends when the steps are in memory, not when a saved write resolved them, so the save that releases a player who leaves right after a trade collects the traded slices. Before the decision, the release waits for the reserved slice up to one renewal period, while it keeps 10 s for its write; an abort frees it at once. |
| A pending state is never dropped unresolved (T2) | `mergeTransaction` puts back a stored pending state exactly as the key held it, also one this build cannot read; `resolveLoad` then fails the load, so a record is never served, or written over, with the lock of a transaction lifted and no abort in its decision key. |
| A credit made meanwhile is kept (T1, T3) | A credit to a reserved slice is refused with `Busy` until the resolution: an operation of the game tries again, a transfer waits in the inbox, which counts `Busy` among the refusals that pass. And the future state is the list of steps, applied by name to the slices as they are at the resolve, not a value that would replace them. |
| Only the holder writes (P1) | Every write of a participant is a write 2 of the session that holds it. The module never writes a record it does not hold; the decision key is the only thing it writes elsewhere. |
| Nothing stays hanging (T6) | The abort timeout before the decision; `resolveLoad` at the next load of each record; `sweepTransactionsAsync` for the keys that are left. A committed transaction that a broken plug-in blocks (`PluginFailed`) is counted and reported as stuck, not waited for as a lease that reopens. |
| The sweep disturbs no live server (T6, P1) | Its sessions come from the quiet load: no release request is ever written, and a held record is taken only inside write 1, on the very holder watched for a lease and its margin. |

## What the module asks of the core

It knows the core only through `KuraTypes.Host`, the plug-in interface of design 11.1, and
uses the types the core defines (`Session`, `SaveContext`, `Plugin`, `Pending`, `Step`...);
`TransactionTypes` keeps what is the module's own. These members of the interface were added for
it, and are in the core with their specs:

| In the core | Why the module needs it |
|---|---|
| `host.steps(session, steps, mode, counterpart, by)`: named operations on the memory of one session, all or nothing, with the slices touched. `"trial"` keeps nothing; `"decided"` keeps the steps without asking the plug-ins whether value may leave, for the plug-in `by` and on slices it reserves only. Every slice is kept before a listener is told. | Step 0 must know that the steps are accepted without changing memory, and a participant with several steps must not be resolved in part. At the resolve of a committed transaction the move was decided at the prepare: a block set since must not leave one side applied alone. The core lets the module's steps through the module's own reservation, so the module never lifts it while they run. |
| `Plugin.changeBlocked(session, slice)`, asked by every update, every operation and every `beforeSave` collector; `host.supports(hook)`. One that throws answers `PluginFailed`. | A reservation that only stopped moves of value let ordinary game code make a committed step refuse (an item marked as dropped): one side of the trade applied alone, and every later load of the other record failing. **The module refuses a core that does not ask the hook** (`createTransactions` raises). |
| A release that waits for a reserved slice its collectors feed, and collects in a later try what the first had to skip (design 7.2). | The save that releases is the last call of the collectors. |
| `loadAsync(id, cancelled, "quiet")` (design 7.5). | The `open` of the sweep must never ask a holder for its record. |
| `SaveContext.written`: whether the call that answered `Saved` wrote the record. | The core answers `Saved` without writing when the key already held this revision or a release of this session. The snapshot of such a call is in no key because of it. |
| `host.storeName(kind)`: the name of a data store of the instance, from the naming function (N3); and `RemoveAsync` in the data store port. | The built-in decision store: a store named like the stores of the records, reached through the storage the instance chose (A18), whose keys are removed once every participant is resolved. |

Since 2026-12-02 the module no longer asks the game for its decision store: `createDecisionStore`
builds one over the data store port, under the name `host.storeName("decisions")` gives, and a
game may still pass a `DecisionStore` (`update`, `remove`, `read`) of its own.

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
7. **`transactions.outcomeAsync`** answers from the first record that holds an outcome. One is enough:
   by `AllOrNothing` a transaction that one participant applied is applied by every other or still
   stored there under its commit decision, and one that a participant aborted is applied by none.
   The `Pending` itself keeps the stricter rule of the design, every participant.
8. **The sweep** is a function given the keys to clear and the ports of a tool
   (`sweepTransactionsAsync`); listing the keys older than `TX_SWEEP_SECONDS` is the tool's part.
9. **A pending state this build cannot read stops the record.** `readZone` hands it back as it
   is (`foreign`), every write carries it through untouched, no other transaction takes its place,
   and the load fails with a count and a warning. A build that reads it resolves it. The design
   had no rule for a value of `meta.tx` that is not a transaction.
10. **A hold is in one phase** (`reserved`, `prepared`, `decided`, `applying`, `asked`,
    `resolved`), and leaves `applying` whatever the host does: steps that throw are a refusal,
    counted once (`transactions.stuck`) and reported with the stack of the error, and the
    reservation stays. `applying` lifts nothing: it only keeps a hold from being resolved again
    from inside its own steps.
11. **Nothing is asked of a session whose release is under way.** Once a release landed, every
    later save of that session answers `Saved` without writing. The coordinator prepares and
    resolves a record only through the session that serves it (`sessionOf`), and leaves any other
    to its next owner.
12. **The decision key and erasure (N6).** A decision holds the names of its records and no game
    data, and lives until its acknowledgements, as requirement N6 of version 6 expects.
13. **A reservation ends with the steps, not with a saved write** (`reserves`). Once the steps
    are in memory they cannot be refused, and what the game or a collector changes after them is
    a change on top, carried by the same write. An aborted transaction applies nothing, so its
    slices are free as soon as the abort is known, also for a participant that is leaving.
14. **The resolution is asked before the steps run**, and taken back if they are refused, with no
    write in between. Asked after them, a listener of the steps that started a save sent the
    steps without their resolution.
15. **A participant that leaves while the commit is on its way keeps its slice reserved.** Its
    steps cannot enter a record that is releasing (the session model forbids a move of value after
    the release began, `broken/Session_ExitWhileReleasing`), and a collector's value written
    under steps that are still to come could make them refuse at the next load. The release
    waits its five seconds and goes without that slice's collectors; the next load applies the
    steps. All or nothing is kept; what those collectors held for that one slice is lost, and
    counted (`collect.reserved`). The window is the one call that writes the commit.

Not built: a two-server
transaction (out of version 1).

## Players and worlds

A game whose worlds are records held by a server, often with no player left on it (requirement
T4, [recipes](guides/recipes.md#records-that-are-not-players)), moves value between a player and
a world: a world chest, an item dropped on the ground of the world, the creation of a world
listed in its owner's record. What the modules do with that today, as the scenarios below prove
it:

| Move | One instance for players and worlds | Two instances (a store of players, a store of worlds) |
|---|---|---|
| A transaction (`transact`) | Yes: a player and a world held by the server are two participants like two players | **No.** Every participant must be held by the instance the module was created on (`Transactions.create(store)` takes one instance; `startTransaction` finds each session through that instance's host only, and refuses the others with `NotLoaded`) |
| A transfer of the inbox (`send`) | Yes | Yes, **only when both instances name the world's key the same**: the same `storeName` for both (the bench does this), so that the record name `world/ww-1` locates the key the worlds instance holds. With a store name of its own for the worlds, the entry goes into a key of `<players store>.world` that nobody holds, and stays there. Both instances create the inbox, and each declares the transfers it sends, with the operation of the other side as a bare name (`{ name = "Bag.receive" }`) when it declares it only there |
| The drops module | An item stays in the dropper's record and goes back to the dropper when they leave: the ground is not saved in the world. To keep it on the ground, move it into the world record (a transaction or a transfer), as `groundDrop` does | The same, from the instance of the players |

**One store for both costs this**: the slices are declared once for both kinds of record, and a
record stores the default of every slice, so a world carries the players' slices (an empty bag,
zero coins) and a player the worlds' (measured on the bench: `ww1001-1` holds `bag`, `coins`,
`mail` and `realm`). Every migration of a slice runs on both kinds, the names of operations share
one namespace, and a `valuables` count runs on worlds too. Nothing is lost by it; it is bytes and
care.

### A world and its index

Creating a world writes two records: an entry in the player's index (the list of their worlds)
and the world record itself. Never an index entry that points to no world the game would show,
never a world created twice:

- **The idempotence key is the id of the world, chosen once from the player's record** before
  anything is written: `w<userId>-<n>`, with `n` a number the player's index keeps. A retry after
  a crash or an Unknown answer uses the same id, never a fresh one; a fresh id per attempt is
  how a world gets created twice.
- **One instance: one transaction**, `claim` on the player (lists the world, refuses one already
  listed) and `found` on the world (refuses one already created). The world is held first, which
  writes an empty record: an empty record is no world to the game (the bench counts them, never
  a breach). A creation that settles `unresolved` is asked again with `outcomeAsync`, or simply
  retried with the same id: a second attempt is refused.
- **Two instances: the intent first.** 1. The player's index lists the world as `creating`, and
  that save is confirmed (`saveAsync` returns `Saved`) before the world is touched. 2. The world
  is created for its owner by an idempotent operation (already created for the same owner: left
  as it is; for another: refused), and that save is confirmed. 3. The entry turns `ready`. The
  game shows only `ready` entries, and at every load of a player finishes the `creating` ones by
  steps 2 and 3 again, with the same id. A crash anywhere leaves at worst a `creating` entry for
  the next load. Writing the index first as `ready`, or the world first with no intent, is what
  the naive library of the scenario does, and it is caught.

A chest and the ground follow the same rule: on one instance each move is one transaction (the
item and the coins leave the player and enter the world record, or neither); on two, each move
is a transfer of the inbox, debited in one write with its outbox entry and credited once by the
holder of the target. The last player leaving with a move in flight, the server shutting down,
the next server taking the world: the move is finished or undone by whoever loads the record
next, as between two players.

## Proof

### Specs

`modules/transactions/*.spec.luau`, 83 tests, in two kinds.

On the simulated world of the bench, with servers on the core: a trade from end to end; the data
untouched and the slices reserved until the decision, for a credit and for a change that moves no
value as for a debit; every refusal of step 0; a prepare that fails, and one that lands and
raises; a coordinator that dies after its prepares, and one that dies at its commit; a resolve
that is not saved; a decision store that cannot be reached, for a while and past the abort
timeout; a load that cannot decide; an acquisition with no lease yet; a closed feature and the
shutdown; a block of moves turned on after the commit, on the coordinator and on the server
that loads the record next; the sweep, with dead and with live holders.

On one server of a memory world (`createTransactionBench`), where a spec calls one function with
a state it made: the pure functions (`mergeTransaction`, `decideTransform`,
`acknowledgeTransform`, `groupSteps`) value by value; `settleSave` given a save that did not
write; steps that throw; a pending state no build here can read, from the merge to the load; the
second resolve of a load whose session ended; a core that lacks the hook; `sweepTransaction` on
ports whose session still holds the pending state; and each check that another check backs,
alone (what a releasing session is asked, the two checks of a prepare, the read `outcomeOf` does
not make). And what the third review asked for: a player who leaves right after a trade, before
the decision, and while the commit is on its way, with a collector that holds coins for the next
save (`reserves.spec`); a listener of the steps that changes a reserved slice, one that starts a
save, one that resolves the hold again; a step that throws and a plug-in that throws, with what
the report says of each (`applyDecision.spec`).

The core's side is in `src/core`: `trySteps.spec` (the trial, the decided steps and whom they
are run for, the lease), `applySteps.spec` (every slice kept before a listener is told),
`changeRefusal.spec` (a reserved slice against an update, an operation, a collector; a
`changeBlocked` that throws), `releaseSession.spec` (a release that waits for a reserved slice,
the bound of the wait, the later try that collects what the first skipped), `saveSession.spec`
(`written`), and `acquireTransform.spec` with `loadSession.spec` for the quiet load (a live
holder is left alone with no request in its key, a still one is taken over after the lease and
its margin, a session of the same server is not ended).

### Scenarios
`bench/transactions`, run with `lune run transactions`. A trade is an item against coins between
two players of one server. Every scenario runs with two libraries on the same host: `ours`, and
`naive`, a transaction made of one write per record, with whole future values and no decision.
The world scenarios move an item and coins between a player and a world record (string id, no
player of its own); their `Split` forms put players and worlds in two instances of each server,
where `naive` is what a game writes by hand there: the debit saved, then the credit saved, and for
a creation the index before the world.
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
| `decisionStoreDown` | T2, E2, T6 | | The built-in decision store, a data store beside the records, fails while six trades run: every call, the removals, the reads, or the writes that land and raise, from seconds to past the abort timeout. The players then change server, and the rest phase sweeps what is left |
| `tradeSoup` | several | | Fifteen minutes of everything on three servers and eight players: trades, gifts, changes of server, failing writes in either store, a freeze, a crash |
| `worldCreation` | T4, T2, P1, T6 | | Four players create worlds, each an index entry and a world record in one transaction, while the server crashes at the write the seed picks, writes fail or land and raise in the stores of players, worlds and decisions, and players leave mid-creation; a shutdown sometimes ends it |
| `worldCreationSplit` | T4, P1 | | The same on servers with two instances: the intent first, then the world, then the entry ready; each player's arrival on the other server finishes the pending entries |
| `worldChest` | T4, T2, T1, I1, P1, T6 | | A server holds a world with no player; three players put items and coins into its chest and take some out, one transaction per move; crash at the write the seed picks, Unknown answers, a player and then every player leaving with a move in flight (the server then holds only the world), a shutdown; the next server takes the world |
| `worldChestSplit` | T4, T3, T1, I1, P1 | | The same with two instances, each move a transfer of the inbox |
| `groundDrop` | T4, T2, T1, I1, P1, T6 | | A player drops an item into the world record, two others race for it at the same instant, the dropper leaves mid-drop, crash at the write the seed picks, and a crash with every player gone; the next server takes the world and the item is picked up there |
| `groundDropSplit` | T4, T3, T1, I1, P1 | | The same with two instances, each move a transfer of the inbox |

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
| T4 | Worlds and indexes (`checkRealms`): every `ready` entry points to a world created for its owner, every created world is listed by exactly one index and created once, no entry is left `creating` once every player came back. The rest phase loads the worlds too, and finishes the pending entries as a game does at each load. The coins and items of the world records count with the players' in T1 and I1. |
| CHECK | No thread threw; the module counted no conflict and no transaction it could not apply; the run came to rest. |

### On which host

The core of the library. A trade node is the node of the transfer scenarios (`bench/transfers`):
`createStore` over the fake data stores of the bench (conflicts, the read cache, calls that
raise after landing, calls held on their way), with the inbox and the dropped items beside the
transactions, registered on the same host as a game registers them. Nothing stands in for the
session protocol any more: the lease, the release request, the takeover of a holder that stays
still and the shutdown are the core's.

Two things changed in the bench when it left the stand-in host, and both say something about a
real game:

- **The sweep does not open a record a live server holds.** The load of the core asks the holder
  for its record, and a live holder gives it: a tool that swept through the plain load would take
  records away from servers with players on them. The `open` of the bench first read the key,
  watched the holder for a lease, then called the plain load: a holder that renewed between the
  second read and the load was still asked for its record. It now calls the quiet load of the
  core (`openSweepSession`, design 7.5), where the check is inside write 1, and the contract is
  written on the port a real tool implements (`SweepPorts.open`).
- **`latePrepare` holds every write of the coordinator to its participant**, not one. The core
  gives a slow call up after its time limit and saves again, so one slow write was followed by a
  fast one that landed, and the naive transaction got through all forty seeds.

### Results

Forty seeds of each scenario, with each library, on the core (`lune run transactions -- sweep
--seeds 40 --library both`, run on the final code, after the third review). Every trade node
has a `beforeSave` collector on the slices it trades, so each run meets a save that skips a
reserved slice and a release that waits for one.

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
| `tradeSoup` | 0 of 40 | 2,161 | 1,349 | 707 | 105 | 0 | 3 |

**No violation of T2, T1, I1, E2, P1 or T6 in 360 runs of the module on the core**, 2,648 trades.
The naive transaction is caught in every scenario, on T2, I1, T1 and the lost gift (T3). "Failed"
counts the trades refused at once (`Refused` 543, `Busy` 96, `NotLoaded` 72, `NotConfirmed` 23) with the
36 aborted. "Never told" is a trade whose server stopped before it could answer. "Unresolved" is
high where the story takes the records away from the coordinator: it then cannot say, and says
so.

Over those runs the module started 1,914 transactions, committed 1,509 and aborted 36 as their
coordinator; 253 records were resolved at their load by another server; 1,756 decision keys were
removed by the servers themselves and the rest by the sweep of the rest phase; a call to the
decision store ran out of tries 88 times. No run counted a transaction it could not apply
(`transactions.stuck`), a conflict, or a pending state it could not read.

How often `frozenCoordinator` reaches the trace of `Transfer_ReportFromMarker` (the decision of
the frozen coordinator landing on a key already removed) was measured on the stand-in host, 13
seeds of 40; it was not measured again on the core.

### Results with worlds

Forty seeds of each world scenario, with each library, on the core (`lune run transactions --
sweep --seeds 40 --scenario <name> --library both`, 2026-12-03, commit `2114634`). "Moves" counts
the transactions of a scenario on one instance, and the inbox legs (an item or coins) of its
`Split` form.

| Scenario | Module: seeds breached | Moves | Done | Failed | Unresolved | Worlds created | Naive: seeds breached |
|---|---|---|---|---|---|---|---|
| `worldCreation` | 0 of 40 | | | | | 638 (56 empty records) | 10 (T4, T2) |
| `worldCreationSplit` | 0 of 40 | | | | | 1,082 | 26 (T4) |
| `worldChest` | 0 of 40 | 4,263 | 1,181 | 2,845 | 216 | | 32 (T2, T3, T1, I1) |
| `worldChestSplit` | 0 of 40 | 8,196 legs | | | | | 40 (T3, I1) |
| `groundDrop` | 0 of 40 | 2,244 | 401 | 1,780 | 41 | | 40 (T2, T1, T3, I1) |
| `groundDropSplit` | 0 of 40 | 4,500 legs | | | | | 20 (T3, I1) |

**No coin or item copied or lost, no index entry pointing to no world, no world created twice,
nothing left pending, in 240 runs of the module.** The naive forms are caught in every scenario:
an index `ready` for a world never created, a move applied on one side, a coin or an item lost
between a debit saved and a credit never written. "Failed" is high by design: the stories move
items the script only believes are there, two players race for every dropped item, and moves
reach players who just left (`Refused`, `Busy`, `NotLoaded`).

### A short shutdown and a failed save

Two families of stories, on servers that read their request budget as on Roblox (60 + 40 x
players writes a minute for the server, a queue of 30 per call, 300 + 20 x players for the
experience), 40 seeds each (`lune run transactions -- sweep --seeds 40 --scenario <name>`,
2026-12-03, commit `7040308`):

- `tradeSaveFails`: before each move, one of its two records is chosen and its next writes fail:
  nothing written (Failed), written and answered with an error (Unknown), a throttle code, or a
  call slower than its timeout that lands later. The failure hits the prepare of that side, or its
  resolve once the other side's prepare is in its key. Between two players (one store) and between
  a player and a world (two stores); 15 % of the moves are followed by a shutdown, 8 % by a crash,
  and the next server takes the records.
- `shutdownBudget<regions>x<players>`: a server holds 20, 100 or 300 region records with 0, 1 or
  10 players, writes throttled at random on top, players and regions move coins and items and the
  regions make progress for two minutes, then BindToClose with moves in flight and writes throttled
  by the experience; the next server takes every region.

| Scenario | Module: seeds breached | Moves | Done | Failed | Unresolved | Records released at shutdown | With a move of value, not released | Next server's longest wait | Naive: seeds breached |
|---|---|---|---|---|---|---|---|---|---|
| `tradeSaveFails` | 0 of 40 | 960 | 1 | 615 | 295 | | | | 40 (T2, T3, T1, I1) |
| `shutdownBudget20x0` | 0 of 40 | 5,071 | 466 | 4,219 | 371 | 22 of 800 | 320 of 328 | 39 s | |
| `shutdownBudget20x1` | 0 of 40 | 5,029 | 1,001 | 3,586 | 432 | 715 of 840 | 67 of 272 | 38 s | |
| `shutdownBudget20x10` | 0 of 40 | 5,081 | 3,700 | 1,069 | 312 | 1,200 of 1,200 | 0 of 84 | 1 s | |
| `shutdownBudget100x0` | 0 of 40 | 5,292 | 0 | 4,957 | 335 | 0 of 4,000 | 3,008 of 3,008 | 91 s | |
| `shutdownBudget100x1` | 0 of 40 | 5,300 | 48 | 5,037 | 214 | 370 of 4,040 | 3,172 of 3,494 | 77 s | |
| `shutdownBudget100x10` | 0 of 40 | 5,245 | 2,691 | 1,849 | 696 | 4,400 of 4,400 | 0 of 1,327 | 3 s | |
| `shutdownBudget300x0` | 0 of 40 | 5,285 | 0 | 5,285 | 0 | 0 of 7,859 | 5,728 of 5,728 | 91 s | |
| `shutdownBudget300x1` | 0 of 40 | 5,340 | 0 | 5,334 | 6 | 463 of 10,910 | 10,440 of 10,900 | 109 s | |
| `shutdownBudget300x10` | 0 of 40 | 5,335 | 534 | 4,546 | 253 | 5,449 of 12,400 | 6,260 of 11,100 | 100 s | |

**No coin or item copied or lost, no trade applied on one side, nothing left pending, in 400 runs
of the module.** A save that fails at the prepare of one side aborts the trade; one that fails at
its resolve leaves the record pending in its key, and its next load, here or on the next server,
resolves it from the decision key. "Done" is near zero in `tradeSaveFails` by design: every move
has a side whose writes fail, so the coordinator cannot see both resolved, and reports
`unresolved` or `failed` while the keys end all or nothing.

The shutdown stories are the measure of the rule of [recipes](guides/recipes.md#how-many-records-a-server-can-hold):
a server under it (20 regions with 10 players, 100 with 10) released every record, every move
of value included; past it the renewals fall behind in play (most moves refused with
`NotConfirmed`, the counts of "Failed") and the shutdown releases what its budget allows, the
records that would lose a move of value first (design 7.7). "With a move of value, not
released" counts records whose value in memory differed from their key when the shutdown began:
the move is undone, never half done. Records the shutdown did not release wait out their lease;
a next server with no player also loads at its own budget, so past 20 regions it had not taken
them all within 10 minutes (`next.unheld` in the summary). The table of the capacity measure is
in the recipe.

### Results with the built-in decision store

Since 2026-12-02 every trade node keeps its decisions in the built-in store, over the fake data
stores of its server and their faults, as a game that passes no store does; the bench's own
store is gone. Ten seeds of each scenario, with each library, on the core (`lune run transactions
-- sweep --seeds 10 --library ours`, then `naive`, run through the heavy queue on commit
`01a7149`, whose code the runs used):

| Scenario | Module: seeds breached | Trades | Done | Failed | Unresolved | Never told | Naive: seeds breached |
|---|---|---|---|---|---|---|---|
| `transactionInterleaved` | 0 of 10 | 10 | 5 | 0 | 3 | 2 | 0 |
| `sameItemTwoTrades` | 0 of 10 | 29 | 9 | 18 | 1 | 1 | 4 |
| `frozenCoordinator` | 0 of 10 | 10 | 0 | 0 | 10 | 0 | 3 |
| `latePrepare` | 0 of 10 | 20 | 10 | 0 | 10 | 0 | 6 |
| `absentParticipant` | 0 of 10 | 10 | 4 | 0 | 0 | 6 | 1 |
| `orphanSweep` | 0 of 10 | 26 | 9 | 0 | 0 | 17 | 0 |
| `prepareFails` | 0 of 10 | 10 | 0 | 0 | 9 | 1 | 7 |
| `creditDuringPending` | 0 of 10 | 10 | 10 | 0 | 0 | 0 | 10 |
| `decisionStoreDown` | 0 of 10 | 59 | 44 | 8 | 7 | 0 | 0 |
| `tradeSoup` | 0 of 10 | 540 | 339 | 178 | 23 | 0 | 2 |

**No violation in 100 runs of the module**, 724 trades. The naive transaction is caught in seven
scenarios within these ten seeds; `transactionInterleaved` and `orphanSweep` catch it at seeds 12,
16 and 11, 16 (`tradeScenarios.spec`), and `decisionStoreDown` does not aim at it: the naive
transaction writes no decision.

What the built-in store cost, measured on `tradeSoup` alone (ten seeds, fifteen minutes each, with
writes that fail or land and raise in either store): 373 transactions started, 650 decision
writes (1.7 a transaction: the decision, the acknowledgements of records resolved elsewhere, and
the tries again after an injected failure), 373 removals of which 372 removed a key, one fresh
read. Over the ten scenarios, a call to the decision store ran out of its tries 42 times, and
every key it left was removed by a later load or by the sweep of the rest phase.

The real service: the core suite on live servers (`lune run realcore`, `bench/realcore`) plays a
`trade` scenario, a player record pays a world record on one server through the built-in store,
and judges it done, both keys holding it, and the decision key removed. It runs in CI on main
(`conformance.yml`) when a file of `bench/realcore` or `src/core` changes; its simulated run
passes (`lune run realcore -- simulate`).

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

A third review, of the module on the core, asked for seven fixes, each now held by a spec that
fails without it:

| What it found | What changed | Spec |
|---|---|---|
| A slice stayed reserved until a saved write resolved the trade, and the save that releases skipped its collectors for good: lost for a player who leaves right after a trade | The reservation ends when the steps are in memory or the abort is known (`reserves`); a release waits for a reserved slice its collectors feed, up to one renewal period and while it keeps 10 s for its write, and a later try collects what the first skipped (`awaitCollectable`, `saveSession`) | `reserves.spec`, `releaseSession.spec` |
| `"decided"` was open to any caller of the public host: value moved past a block of moves | Accepted only for the registered plug-in passed as `by`, on slices it reserves; only its own `changeBlocked` is skipped | `trySteps.spec` |
| The reservation was lifted while the listeners of the steps ran, and a second step on a slice wrote over a listener's change | The reservation stands during the steps; every slice is kept before a listener is told | `applySteps.spec`, `applyDecision.spec` |
| The sweep read the owner, then called the plain load: a holder that renewed in between was asked for its record | The quiet load of the core: no request, and the takeover decided inside write 1 | `acquireTransform.spec`, `loadSession.spec` |
| The report of a transaction that cannot be applied lost the stack `trySteps` kept | The detail of the refusal is in the warning | `applyDecision.spec` |
| A `changeBlocked` that throws answered `NotConfirmed` (then named `Frozen`), which the module waits for: stuck and uncounted | `PluginFailed`, counted (`plugin.changeBlockedFailed`, `transactions.stuck`) and reported | `changeRefusal.spec`, `applyDecision.spec` |
| `attempt` and three plain `pcall`s kept only the text of an error | The stack is taken inside the handler (since the merge with the version 7 surface: `safeRun`, the one helper, and `askHook` for the hooks) | `createPending.spec`, `releaseSession.spec`, `trySteps.spec` |

Fixing the third brought out one more hole, which nobody had listed: the resolution was asked
after the steps, so a `changed` listener that started a save from inside them sent a write with
the steps in its data and the transaction still pending. Had the server stopped before its next
write, the next owner would have applied the steps a second time (E2). The resolution is now
asked first (item 14), with its spec in `applyDecision.spec`.

**The models were not changed, and TLC was not run again.** None of this adds a step to a
protocol: the quiet load is the load of `Session.tla` without its request (fewer steps, the same
conditional takeover); a release that waits is a release that happens later, with value unable
to move, as it already is while releasing; a write that carries a resolution together with a
change made after the steps is the resolve of `Transfer.tla` followed at once by an owner's
write, with nothing in between. What would add a step is letting decided steps into a session
whose release was asked for (item 15): that is not built, because it needs the model first.

### Mutation

138 mutants of the module, each one changed place (`bench/transactions/mutants.luau`, applied by
`lune run mutate`), each followed by the specs of the module and of the scenarios under a time
limit and a memory limit. **All 138 make specs fail**: 135 end the run with its failures counted,
two are stopped by the memory limit (a mutant that runs away), and one, the mutant of
`callDecisions` that takes a call that returned for one that raised, fails 26 tests and then
leaves the main thread of the runner waiting for ever, on which Lune exits with 0 and no
summary. A run of the specs is therefore to be read by its last line, not by its exit code
alone; the runner is to be made to fail in that case. The 18 mutants added for the third review
are in `mutantsOfReservations.luau`. The fixes of the core have no mutant list: the reverse of
each one (19 changes) was applied by hand, and each makes a spec of `src/core` or
`src/libraries` fail. Every broken variant of the model has its mutants: `CommitBeforeAllPrepared` (2),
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

- The tool that lists the decision keys older than `TX_SWEEP_SECONDS` and calls
  `sweepTransactionsAsync`, over Open Cloud, with an `open` that leaves live holders alone (see "On
  which host").
- The per-player limit of E6 behind `allow`.
- `modules/transactions/**` in the paths of `conformance.yml`, so that a change of the module
  alone runs the trade of the core suite: the token of the missions cannot edit a workflow.
- A participant that leaves while its commit is being written loses what the collectors of the
  reserved slice still held (item 15 above). Closing that window means letting decided steps
  into a session whose release was asked for and not sent yet: a new state of the session
  protocol, to add to `spec/Session.tla` and check before it is built.
- A trial on the real service with several servers racing for one decision key: the core suite
  plays one trade on one server, with no race. The decision key is the first value of the library
  written by a compare and set that several servers may race for.
- A transaction between records of two instances (a store of players and a store of worlds):
  refused today with `NotLoaded`. A design proposal waits for the owner's decision (the module
  created over several instances, each participant routed to the instance that holds its kind of
  record, one decision store); until then a game moves value between its two stores through the
  inbox, with one store name for both (see "Players and worlds").
