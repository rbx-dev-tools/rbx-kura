# Transactions

The module under `modules/transactions`: what it guarantees, how a game uses it, what it asks
of the core, and how it is proved. The protocol is the one of [`design.md`](design.md), section
11.4, as the model checker left it ([`spec/Transfer.tla`](../spec/Transfer.tla),
[`spec/README.md`](../spec/README.md)); this page says what the code added to it and where it
stands. The requirement ids (T2, T6, E2, I1, P1) are those of
[`requirements.md`](requirements.md).

## What a game writes

<!-- example: transactions/whatAGameWrites -->
```luau
local transactions = Transactions.create(store)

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
    print(result)
end)
```

- A **step** is a named operation of the game on one record. All the steps happen, in every
  record, or none does. What a step is given is checked against what its operation takes, under
  both type solvers.
- The decisions go to a store the library keeps (design 11.4, "The built-in decision store"): a
  data store of the instance named by the naming function, `<storeName>.decisions`.
  `config.decisions` takes a store of the game's own instead.
- An operation a step names **stays declared and keeps accepting the arguments of earlier
  versions** for as long as a record may hold the step: a record whose server stopped mid-trade
  runs it at its next load, perhaps on a newer version of the game, and fails every load until a
  version runs it ([Trades](modules/trades.md#updating-a-game-that-trades)).
- The decision store **never changes while a record may hold a pending transaction**: keep
  `config.storeName` and `config.decisions` from one version to the next. A load asks the store
  it is given for the abort, and nothing tells it the trade was decided in another one (design
  36.6) ([Trades](modules/trades.md#where-the-decisions-are-kept)).
- `transact` never yields. What can be refused with nothing written is refused at once, with the
  reason of the refusal: `NotLoaded`, `NotConfirmed`, `Busy`, `Closing`, what an `allow` hook of the game answers,
  the refusal of an operation (`Refused` with its detail), `Invalid`.
- In version 1 **every record of a transaction is held by the server that runs it** (requirement
  T2), in the store the module was created on or in any other store of that server given to it
  (`Transactions.create(players, { instances = { worlds, chests } })`, [below](#players-and-worlds)).
  Value that must cross servers goes through the inbox.
- `transactions.outcomeAsync(id, ids)` reads what the records of a transaction hold about it:
  `"applied"`, `"aborted"`, or nil while none says. It is how a transaction that settled as
  `unresolved` is settled later.
- `transactions.busy(id, slice)` says whether a transaction reserves a slice of a held record, for
  an interface that greys out a button: from step 0 until its steps are in memory, or its abort
  is known.
- `sweepTransactionsAsync(ports, ids)` is the tool side of requirement T6: it is given decision keys and
  clears them through short sessions.

## What a trade costs

**A trade costs two writes per participant record and two calls on the decision store, whatever
the number of its steps** (design 36.9): a prepare and a resolve per record, the decision and its
removal. Each is one request of the write budget (an `UpdateAsync` also draws a read, from the
larger read budget, section 0 of [`requirements.md`](requirements.md)). Measured by
`lune run transactions -- cost` and proved by `measureTradeCost.spec`, with one, ten and forty
items:

| Participants (instances) | Record writes | Decision calls | Write requests per trade |
|---|---|---|---|
| 2 | 4 | 2 | 6 |
| 3 | 6 | 2 | 8 |
| 4 | 8 | 2 | 10 |

**The arguments of the steps are stored too.** A prepare writes the steps of its record beside
the data until the resolve, so a record in a trade holds its arguments twice for that time: once
as they are, and once applied at the resolve. An argument may be a string of any bytes (the file
of a region): a string that is not UTF-8 is stored as a buffer, base64 as `serializers.bytes`
stores it, and the operation receives the same string back (`storableBytes`, spec "a step whose
arguments hold bytes that are not UTF-8 commits"). Before 2026-12-04 such a string made every
prepare fail with `PrepareFailed`. Plan the size of a record with its largest step: a step that
carries a whole region file needs the record to fit the file twice, plus a third of it for base64,
under `maxBytes`. A step that carries only what changed (the chunks a batch touched) keeps that
small.

These are gross counts: each record write is a full save that renews the lease and moves the
next renewal of its session a period later, so the net cost over a minute is lower. The table
below plans with the gross count.

What that buys, against the experience's write budget of 300 + 20 per connected player a minute
(section 0), the binding one at scale (a server's own rate is 60 + 40 per player). Renewals take
6 of each player's 20 (E10); `budgetReserve` leaves the game half of what players bring, so plan
on **10 writes per player a minute** for everything the game itself writes, trades included:

| Players in the experience | Writes a minute for the game | Trades a minute, 2 participants | 3 participants | 4 participants |
|---|---|---|---|---|
| 10 | 100 | 16 | 12 | 10 |
| 50 | 500 | 83 | 62 | 50 |
| 100 | 1,000 | 166 | 125 | 100 |
| 1,000 | 10,000 | 1,666 | 1,250 | 1,000 |

That is about **1.6 two-party trades per player a minute**, on average over the experience. A
trade per click is fine for trades; it is not for a chest that players empty item by item. Three
patterns keep the count down:

**Many items in one trade.** Forty items cost the writes of one: one step per item, one call.

<!-- example: transactions/costPatterns.manyItems -->
```luau
-- Forty items cost the writes of one: one step per item, one trade.
local function putAllInChest(userId: number, worldId: string, items: { string }): Kura.Pending<nil>
    local steps: { Kura.OperationStep } = {}
    for _, item in items do
        table.insert(steps, transactions.step(userId, give, item))
        table.insert(steps, transactions.step(worldId, stash, item))
    end
    return transactions.transact(steps)
end
```

A death that drops a whole inventory on the ground of a world is one trade of two participants,
6 writes, for 40 items or 400 (scenario `deathDrop`).

**A batched chest session.** The moves of an open chest pile up and go as one trade when the
chest closes and every few seconds from the game's loop; a move undone before the commit costs
nothing.

<!-- example: transactions/costPatterns.chestSession -->
```luau
-- The moves of an open chest pile up, and go as ONE trade when the chest closes and every few
-- seconds from the game's loop. A move undone before the commit costs nothing.
local function openChest(userId: number, worldId: string)
    local moves: { [string]: "take" | "put" } = {}
    local session = {}
    function session.take(item: string)
        if moves[item] == "put" then
            moves[item] = nil
        else
            moves[item] = "take"
        end
    end
    function session.put(item: string)
        if moves[item] == "take" then
            moves[item] = nil
        else
            moves[item] = "put"
        end
    end
    -- Nil when there is nothing to commit. A refused commit applies none of its moves.
    function session.commit(): Kura.Pending<nil>?
        local steps: { Kura.OperationStep } = {}
        for item, move in moves do
            if move == "take" then
                table.insert(steps, transactions.step(worldId, pick, item))
                table.insert(steps, transactions.step(userId, receive, item))
            else
                table.insert(steps, transactions.step(userId, give, item))
                table.insert(steps, transactions.step(worldId, stash, item))
            end
        end
        table.clear(moves)
        return if #steps > 0 then transactions.transact(steps) else nil
    end
    return session
end
```

What is at risk: **on a crash, the moves not yet committed, never an item.** Until its commit an
item has not left its record, so nothing is lost or copied; the player sees the moves undone. And
a commit is all or nothing: when two players race for the same item, the one whose commit comes
second is refused whole, the moves it held that did not conflict included, and the game shows the
chest as it is. `chestFrenzy` runs two and three players grabbing the same item in a random order
both ways, under crashes, Unknown answers, players leaving mid-move and shutdowns: nothing copied,
lost or stuck in either. Batching is safe; what it trades away is the moves of a refused or
uncommitted pile. A game that cannot accept that commits **one trade per move**, 6 writes each,
the same safety at the full price. Either way, a chest takes one trade at a time: a second one
started while the first is in flight (about a second) is refused with `Busy`, and the game tries
again.

**A ground drop that stays in the dropper's record.** The [drops module](modules/transfers.md)
marks the item as dropped in the dropper's own record (one save, no trade) and a pick-up is one
transfer of the inbox; the item goes back to the dropper when they leave. Moving it into the
world record instead (to keep it on the ground after the dropper leaves) is a trade, 6 writes.

<!-- example: modules/drops.calls -->
```luau
-- The item id first, then the arguments the four operations are given.
drop = function(userId: number, swordId: string): Kura.Result<nil>
    return drops.drop(userId, sword, swordId, { id = swordId })
end,
pickUp = function(pickerId: number, swordId: string): Kura.Pending<nil>
    return drops.pickUp(pickerId, swordId)
end,
```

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
| A decision is made once (T2) | `decideTransform` keeps what the key holds. The value is written again instead of cancelling the write, so the answer is the one the key held at the commit, never a cached one (P7). A value this build cannot read as a decision is never written over, and a decision that names other participants (another transaction under the same id) is never adopted: the transaction stays undecided here, counted (`transactions.decisionUnreadable`, `decisionMismatched`) and reported, and a load of its record fails. |
| The key outlives every prepared participant (T2) | `finishDecision` removes it only when the caller saw every participant resolved by a saved write, or when the acknowledgements in the key are complete. `sweepTransaction` acknowledges a record only from inside a session that found no pending state for the transaction. |
| A retry, or a late copy, applies at most once (E2) | `mergeTransaction` refuses a prepare for a transaction the key holds an outcome of; `resolveInMemory` applies the steps once per hold; a resolve asked again finds the outcome recorded and changes nothing. The revision check of write 2 refuses late copies before any of this. |
| The result is what the keys hold (T2, A6) | `settleSave` reads the outcome from what a saved write of the participant left in its key: the zone its transform saw merged with its snapshot when the call wrote, the zone it saw and nothing else when the core answered `Saved` without writing (`SaveContext.written`). The decision the coordinator read is never reported. |
| One transaction at a time per record (T2) | `startTransaction` refuses `Busy` while a hold or a stored pending state exists; `mergeTransaction` refuses a prepare while another is pending. |
| A committed step is still accepted at the resolve (T2) | `changeBlocked` answers `Busy` for the reserved slices of a held record until the steps are in memory: no update, no operation, no `beforeSave` collector and no listener of the steps changes them, whether or not value leaves. The steps are then applied as decided, so no plug-in that blocks moves of value meanwhile (a support hold) stops them, and no size limit of the library either: the other slices keep working and may grow meanwhile, so a record at its limit at the resolve still takes the steps (design 11.4, "Decided steps and the size limits"). The value limit of the service still holds at the save. |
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
15. **A participant that leaves while the commit is on its way keeps its slice reserved until
    the decision reaches it, or its release can wait no longer.** A collector's value written
    under steps that are still to come could make them refuse at the next load, so the collectors
    skip a reserved slice. Since 2026-12-01 the release waits for the reservation
    (`awaitCollectable`): at most one renewal period, and only while 10 s of its 25 s are left
    for its write. A decision that comes meanwhile is put in the memory of the releasing session
    (decided steps enter a session in `Releasing` while the time of its lease runs, `applySteps`
    and `leaseRunning`), and the release collects and carries the steps and their outcome. A
    decision that comes later finds the try of the release gone without that slice's collectors
    (`collect.reserved`), and the key still holding the pending state: the next load applies the
    steps. All or nothing is kept; what those collectors held for that one slice is lost, unless
    that try fails and a later one collects it. The window is now a decision that reaches this
    server later than the wait of the release: a slow or unreachable decision store. Closing it
    is proposed below, not built.
16. **Decided steps pass the size limits of the library** (review of 2026-12-04), the slice's
    `maxBytes` and the record's `RECORD_MAX_BYTES`. The reservation keeps the touched slices as
    they were, not the others: grown to the record's limit between the prepare and the resolve,
    they made the committed steps answer `TooLarge`, which is no transient reason, so the trade
    stayed stuck and every load of the record failed. The trial still asks both limits, and the
    save the value limit of the service.
17. **A decision key this build cannot read is left as it is** (review of 2026-12-04). It was
    taken for an absent key, so a load asked for the abort and wrote it over: a commit in a
    later format of the decision, met by a server of 1.0.0 during a rolling update, became an
    abort with the other side applied. `decideTransform` now writes nothing over such a value
    and answers `unreadable`; the coordinator waits on it as on a store it cannot reach, and a
    load fails, as for a pending state it cannot read (item 9).
18. **A decision is adopted only for its own participants** (review of 2026-12-04). Ids are
    unique only as long as job ids are: services a game made itself, a test harness, or a
    decision store two games share can give two transactions one id, and the second adopted the
    decision of the first. `decideTransform` compares the participants, in any order, and on a
    mismatch writes nothing and answers `mismatched`: counted, reported as an id used twice, and
    waited on as an unreachable store, so the coordinator decides once the other key is removed.

Not built: a two-server
transaction (out of version 1).

### Proposed, not built: a release that asks the decision key

Proposed on 2026-12-07 to close the window of item 15, and checked with TLC
(`spec/TransferRelease.tla`, results in `spec/README.md`). Nothing of it is in the code: the
owner decides.

**The window as it is.** A player leaves while a trade of theirs is prepared. Their release
waits for the reserved slice (`awaitCollectable`), at most one renewal period and only while
10 s of its 25 s are left for its write. When the decision reaches this server in that time,
the release carries the steps, their outcome and the collectors. When it comes later (the
commit write slow or failing, the decision store throttled), the try leaves without the
collectors of the reserved slice, and lands: what they held is lost (`collect.reserved`), the
key keeps the pending state, and the next load applies the steps. Nothing else is lost: all or
nothing, at most once and the report hold, and the model checks that too (`TransferRelease_built`).

**The change.** When the wait ends with a slice still reserved by a transaction whose decision
is not in the memory of the session, the release does not leave at once: the session asks the
decision key for the abort itself, as `resolveLoad` does at a load, and puts in its memory the
decision the key answers (`resolveInMemory`): the steps of a commit with `applied` asked, or
`aborted`. The reservation ends there, and the try collects every slice and carries the steps
and their outcome together. If the call fails, or answers `unreadable` or `mismatched`, the try
leaves as it does today, counted. In the code:

- the core: a hook of `Plugin`, asked by `releaseSession` after `awaitCollectable` when it
  answers that a slice is still reserved, which may yield, bounded by what the release has
  left minus `RELEASE_WRITE_SECONDS`; the wait shortened by one call timeout, so that the write
  still lands within the lease its last renewal began;
- the transactions module: that hook, for each hold of the session in `reserved` or `prepared`,
  calls `decide` with `"aborted"` and passes the answer to `resolveInMemory`; nothing else
  changes. A teleport could ask the same before its one write, instead of being cancelled.

**The session.** The steps enter while the release is asked for and its write not sent yet, with
the time of the lease running: the rule `ExitBeforeSnapshot` of `spec/Session.tla`, which treats
them as value that leaves, and which `Session_decided.cfg` checks, with late writes in
`Session_decided_late.cfg`. As built, the coordinator's decision may also enter after a try left;
`Session.tla` would call that a move of value after the release was sent
(`broken/Session_ExitWhileReleasing`), but decided steps let nothing out that the decision key
had not made durable, and `TransferRelease_built` checks that no key loses or doubles anything
by it: every write that carries them carries their outcome, and a try that left without them
leaves the pending state for the next owner.

**What each condition is for**, each shown by a broken variant that TLC fails:

| Condition | Without it | Variant |
|---|---|---|
| The release asks before a try that would skip a reserved slice. | The window above. | `TransferRelease_AsBuilt` (`CollectorsKept`) |
| It asks for the abort, a write, not a read of the key. | An absent decision read as an abort, then the commit lands: one side applied. | `TransferRelease_ReadsWithoutAsking` (`AllOrNothing`) |
| It keeps the decision the key answered, not the abort it asked for. | The commit was there first: one side applied, this one aborted. | `TransferRelease_TakesAskedAbort` (`AllOrNothing`) |
| The steps and their outcome are in one snapshot (item 14). | The next owner applies the steps a second time. | `TransferRelease_StepsWithoutOutcome` (`AtMostOnce`) |
| The write records the outcome where the prepare never landed (`mergeTransaction` already does). | The session's own prepare lands late, after the abort was recorded nowhere, and a commit created again on a removed marker finds it. | `TransferRelease_RecordsNothing` (`Conservation`) |

**What it costs.** One call on the decision key, only for a release that waited its whole bound.
A trade whose commit was still on its way may end aborted because one of its players left at
that instant: it is the race of a load that asks for the abort, already modelled, and the
coordinator reports from the keys (`failed`, nothing applied). The release of that player comes
one call later, within its bound.

**What it would need before it is built.**

- Specs: `releaseSession.spec`, the hook asked only when a reserved slice outlives the wait, and
  the release collecting after it; `reserves.spec`, a player who leaves while the commit is
  slower than the wait, released with the trade and the collector (`collect.reserved` not
  counted), the abort the release asked for winning over a commit still on its way, and a
  decision store that cannot be reached (released without the collector, counted);
  `runTransaction.spec`, a coordinator whose commit loses to that abort reports `failed`.
- Mutants of the module, one per broken variant above (a read for the ask, the asked abort for
  the answer, the hook not asked).
- A bench scenario: a player who leaves while the decision store answers slower than one renewal
  period, over seeds, checking conservation and that `collect.reserved` stays at zero unless the
  decision store fails.

## Players and worlds

A game whose worlds are records held by a server, often with no player left on it (requirement
T4, [recipes](guides/recipes.md#records-that-are-not-players)), moves value between a player and
a world: a world chest, an item dropped on the ground of the world, the creation of a world
listed in its owner's record.

**The two-store way, the one to use: a store of players, a store of worlds, one module over
both.** `config.instances` lists the other stores of the server a trade may touch (worlds,
chests, loot tables, any number, design 36). Each step goes to the store that declares its
operation; when two stores declare it, to the one holding the step's record. One call, the same
outcomes, the same guarantees as between two players:

<!-- example: transactions/twoStores -->
```luau
-- One module over both stores, created before any record is loaded.
local transactions = Transactions.create(players, { instances = { worlds } })

local bag = players.slice<<Items>>({ key = "bag", default = { items = {} } })
local chest = worlds.slice<<Items>>({ key = "chest", default = { items = {} } })
local give = bag.operation({
    name = "Bag.give",
    run = function(data, item: string): (Items?, string?)
        if not data.items[item] then
            return nil, "NotThere"
        end
        data.items[item] = nil
        return data, nil
    end,
})
local stash = chest.operation({
    name = "Chest.stash",
    run = function(data, item: string): (Items?, string?)
        data.items[item] = true
        return data, nil
    end,
})

-- Never yields. The player loses the item and the chest gets it, or neither.
local function putInChest(userId: number, worldId: string, item: string): Kura.Pending<nil>
    return transactions.transact({
        transactions.step(userId, give, item),
        transactions.step(worldId, stash, item),
    })
end
```

- **The decisions go to the first store's decision store** (`<players storeName>.decisions`). A
  record of another store names that store in the trade (`<storeName>:<record>`), so a record
  that loads on a server where the first store is not open is still resolved: the decision is
  found by the record's own pending state, which names its group. Keep the same first store for
  as long as a record of the group may hold a pending trade; a record whose pending state names
  another group is refused at its load (`transactions.loadForeign`), never resolved against the
  wrong decision store.
- **Closing**: a trade is not committed while the store of any of its participants is closing.
- **Refused at once**: an operation no store declares (`UnknownOperation`), a record no store of
  the group holds (`NotLoaded`), a step two stores both declare and both hold (`Invalid`,
  `Ambiguous`). Nothing else is assumed about the kind of a record: no `player/` or `world/`
  rule. Up to `maxParticipants` records (4) across all the stores.
- **The inbox does not cross two store names**: its counters of partners are kept by record name,
  so a transfer between two stores of different names would need a change of its stored form
  (design 36.11). Between stores of different names, use a trade.

**The one-store way**: players and worlds in one store. A player and a world held by the server
are two participants like two players. It costs this: the slices are declared once for both kinds
of record, and a record stores the default of every slice, so a world carries the players' slices
(an empty bag, zero coins) and a player the worlds' (measured on the bench: `ww1001-1` holds
`bag`, `coins`, `mail` and `realm`). Every migration of a slice runs on both kinds, the names of
operations share one namespace, and a `valuables` count runs on worlds too. Nothing is lost by
it; it is bytes and care. The inbox crosses two instances only in this setup, both with the same
`storeName`.

| Move | One store for players and worlds | Two stores, one module over both |
|---|---|---|
| A transaction (`transact`) | Yes | Yes, one call (`instances`) |
| A transfer of the inbox (`send`) | Yes | Only when both instances share the `storeName`; otherwise use a trade |
| The drops module | An item stays in the dropper's record and goes back to the dropper when they leave. To keep it on the ground, move it into the world record by a trade, as `groundDrop` does | The same |

### A world and its index

Creating a world writes two records: an entry in the player's index (the list of their worlds)
and the world record itself. Never an index entry that points to no world the game would show,
never a world created twice:

- **The idempotence key is the id of the world, chosen once from the player's record** before
  anything is written: `w<userId>-<n>`, with `n` a number the player's index keeps. A retry after
  a crash or an Unknown answer uses the same id, never a fresh one; a fresh id per attempt is
  how a world gets created twice.
- **One transaction**, `claim` on the player (lists the world, refuses one already listed) and
  `found` on the world (refuses one already created), in one store or across two. The world is
  held first, which writes an empty record: an empty record is no world to the game (the bench
  counts them, never a breach). A creation that settles `unresolved` is asked again with
  `outcomeAsync`, or simply retried with the same id: a second attempt is refused.
- **Without a module over both stores** (two stores and no `instances`), the intent first: 1. the
  player's index lists the world as `creating`, and that save is confirmed (`saveAsync` returns
  `Saved`) before the world is touched; 2. the world is created for its owner by an idempotent
  operation, and that save is confirmed; 3. the entry turns `ready`. The game shows only `ready`
  entries, and at every load of a player finishes the `creating` ones by steps 2 and 3 again.
  Writing the index first as `ready`, or the world first with no intent, is what the naive
  library of the scenario does, and it is caught. (This form was proved by `worldCreationSplit`
  before groups existed, results of 2026-12-03 at commit `2114634`; the scenario now runs the one
  transaction across two stores.)

A chest and the ground follow the same rule: each move is one transaction, the item and the coins
leave the player and enter the world record, or neither, in one store or across two. The last
player leaving with a move in flight, the server shutting down, the next server taking the world:
the move is finished or undone by whoever loads the record next, as between two players.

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
`acknowledgeTransform`, `routeSteps`) value by value; `settleSave` given a save that did not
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
where the module runs one group over both (design 36) and `naive` is what a game writes by hand
there: the debit saved, then the credit saved, and for a creation the index before the world.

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
| `tradeSoupSwarm` | several | | The same soup, where each seed turns each kind of fault off or on at one of three levels: errors, committed errors, late commits (a write that raised and lands seconds later), delays, transforms run twice, freezes, crashes, the cache's lifetime, clock jumps ([swarm testing](bench.md#4-faults-that-vary-from-one-run-to-the-next-swarm-testing)) |
| `worldCreation` | T4, T2, P1, T6 | | Four players create worlds, each an index entry and a world record in one transaction, while the server crashes at the write the seed picks, writes fail or land and raise in the stores of players, worlds and decisions, and players leave mid-creation; a shutdown sometimes ends it |
| `worldCreationSplit` | T4, T2, P1, T6 | | The same on servers with two instances, one group: one transaction across the two stores for the index and the world |
| `worldChest` | T4, T2, T1, I1, P1, T6 | | A server holds a world with no player; three players put items and coins into its chest and take some out, one transaction per move; crash at the write the seed picks, Unknown answers, a player and then every player leaving with a move in flight (the server then holds only the world), a shutdown; the next server takes the world |
| `worldChestSplit` | T4, T2, T1, I1, P1, T6 | | The same with two instances, one group: each move one transaction across the two stores |
| `groundDrop` | T4, T2, T1, I1, P1, T6 | | A player drops an item into the world record, two others race for it at the same instant, the dropper leaves mid-drop, crash at the write the seed picks, and a crash with every player gone; the next server takes the world and the item is picked up there |
| `groundDropSplit` | T4, T2, T1, I1, P1, T6 | | The same with two instances, one group: each move one transaction across the two stores |
| `chestFrenzy` | T2, T1, I1, E2, T6 | | Two or three players grab the same item of one world chest in a random order, a few hundredths of a second apart, across two instances, one trade per move; crash at the write the seed picks, Unknown answers, a player and the last player leaving mid-move, a shutdown; the next server takes the chest |
| `chestFrenzyBatched` | T2, T1, I1, E2, T6 | | The same with each player's moves batched into one trade per chest session (on close, on leaving, every 5 seconds); a crash loses the uncommitted pile |
| `deathDrop` | T2, T1, I1, E2, T6 | | A player dies and 40 to 48 items fall to the ground of a world in one trade across two instances; the killer first, then one or two others race for each item, the dead player rage quits or respawns; crash right after the death, during pick-ups, or with nobody left; after a timer what lies there despawns, a declared destruction |
| `storeSpan` | T2, T1, I1, E2, T6 | | Trades over three and four stores of one server (players, a world, a chest, a loot table), each one call; crash at the write the seed picks in any store, Unknown answers on every store and on the decisions, players leaving mid-trade, a shutdown; the next server takes the three records |
| `worldPurchase` | T5, T2, T4, E2, P1, T6 | | Players buy an effect for a whole world, on its server or from a lobby: the receipt credits a voucher in the buyer's record, a trade across two instances spends it on the world (design 37); crash at the write the seed picks on the lobby or the server of the worlds, Unknown answers, players leaving mid-purchase, receipts presented again on another server (granted ones too), the server of the worlds shutting down; at the end one server holds every world and buyer, presents what is not granted and spends every voucher. Judged by `checkPurchases`: each purchase on its world exactly once |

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
sweep --seeds 40 --scenario <name> --library both`, 2026-12-03, on the branch
`feat/cross-instance-trades`, at the `test(bench)` commit that adds the scenarios across
instances of one group, design 36). The module's counts on one instance are those of commit
`2114634`, to the unit. "Moves" counts
the transactions started; "Failed" is high by design: players race for the same item, and a record
takes one transaction at a time (`Busy`).

| Scenario | Instances | Module: seeds breached | Moves | Done | Failed | Unresolved | Worlds created | Naive: seeds breached |
|---|---|---|---|---|---|---|---|---|
| `worldCreation` | 1 | 0 of 40 | | | | | 638 (56 empty records) | 9 (T4) |
| `worldCreationSplit` | 2 | 0 of 40 | | | | | 635 (56 empty records) | 26 (T4) |
| `worldChest` | 1 | 0 of 40 | 4,263 | 1,181 | 2,845 | 216 | | 32 (T2, T3, T1, I1) |
| `worldChestSplit` | 2 | 0 of 40 | 4,287 | 1,282 | 2,844 | 144 | | 30 (T2, T3, T1, I1) |
| `groundDrop` | 1 | 0 of 40 | 2,244 | 401 | 1,780 | 41 | | 40 (T2, T1, T3, I1) |
| `groundDropSplit` | 2 | 0 of 40 | 2,246 | 425 | 1,785 | 13 | | 40 (T2, T1, T3, I1) |
| `chestFrenzy` | 2 | 0 of 40 | 3,521 | 1,511 | 1,876 | 111 | | 40 (T2, T3, I1) |
| `chestFrenzyBatched` | 2 | 0 of 40 | 1,464 | 721 | 655 | 70 | | 40 (T2, T3, I1) |
| `deathDrop` | 2 | 0 of 40 | 1,620 | 879 | 705 | 12 | | 28 (T3, I1, T2) |
| `storeSpan` | 4 | 0 of 40 | 1,938 | 1,494 | 360 | 55 | | 20 (T3, T2, I1) |

**No coin or item copied or lost, no index entry pointing to no world, no world created twice,
nothing left pending, in 400 runs of the module, over every record of every store.** The naive
forms are caught in every scenario: an index `ready` for a world never created, a move applied on
one side, a coin or an item lost between a debit saved and a credit never written. The batched
chest session moves the same items with 1,464 trades where one trade per move takes 3,521. In
`deathDrop` each death is one trade of 40 to 48 items; what lies on the ground at the timer
despawns as a declared destruction and stays counted. The scenarios between players of the table
of results above were run again for 40 seeds on this branch: 0 breached in each.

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

### Results of a purchase that acts on a world

Forty seeds of `worldPurchase` with each library, on the core (`lune run transactions -- sweep
--seeds 40 --scenario worldPurchase --library both`, 2026-12-03, branch `feat/world-purchases`,
through the heavy queue; design 37). The naive library spends the voucher and applies the effect
in two writes, one per record.

| Library | Seeds breached | Purchases | Granted | Receipts presented | Applied to a world | Trades started | Done | Failed | Unresolved |
|---|---|---|---|---|---|---|---|---|---|
| Module | 0 of 40 | 1,120 | 1,120 | 1,801 | 1,120 | 1,250 | 780 | 458 | 10 |
| Naive | 40 of 40 (T2 x328, T5 x230, E2 x141) | | | | | | | | |

**Each of the 1,120 purchases acts on its world exactly once**, none lost once Roblox was told
`PurchaseGranted`, none applied twice. 584 receipts presented again were answered from the
purchase ids already saved; 96 reached a server where the buyer had no session yet and answered
`NotProcessedYet`. Of the 458 trades that failed, 438 were `Busy` (two buyers redeeming on the same
world at the same instant: the voucher waits for the next call), 10 aborted and 10 refused while
value could not move; each of their vouchers was spent later. The naive form is caught in every
seed: a voucher removed and the world never written (T5), the world written and the voucher kept,
then spent again (E2). Not reached, by the bench nor by the example's spec: a grant at the very instant a trade holds
the buyer's vouchers. The core refuses it as it refuses every change to a reserved slice
(`changeRefusal`), and the receipt then answers `NotProcessedYet`.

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
whose release was asked for (item 15). It was built later the same day, before its model; the
model came on 2026-12-07 (`spec/TransferRelease.tla`, below) and found no hole in it.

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
- A participant whose decision comes later than the wait of its release loses what the
  collectors of the reserved slice still held (item 15 above). The change that closes it is
  modelled and checked, not built: "A release that asks the decision key" below.
- A trial on the real service with several servers racing for one decision key: the core suite
  plays one trade on one server, with no race. The decision key is the first value of the library
  written by a compare and set that several servers may race for.
- The inbox between two stores of different names (design 36.11): its counters of partners are
  kept by record name, so it needs a change of its stored form. Trades cross them today.
- The real-service run of a trade across two instances: the core suite plays a trade on one store.
