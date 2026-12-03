# Transfers and dropped items

The two modules under `modules/inbox` and `modules/drops`: what they guarantee, how a game
uses them, what they ask of the core, and how they are proved. The protocol is the one of
[`design.md`](design.md), section 11.3; this page says what the code added to it and where it
stands. The requirement ids (T1, T3, E2, I1) are those of [`requirements.md`](requirements.md).

## What a game writes

```luau
local inbox = createInbox(store)
local giftCoins = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })

-- The debit is in memory at once; the delivery is observable.
local gift = inbox.send(fromUserId, toUserId, giftCoins, { amount = 50 })
gift.settled(function(result)
    -- { ok = true } once the gift is durably in the target's record, on any server or offline
end)
```

- A **message** is a transfer whose debit moves nothing. It is delivered exactly once and, for one
  pair of records, in the order sent.
- A transfer of a **unique item** needs nothing more: the ids the debit takes out of the slice's
  `uniques` travel in the entry, and the credit must bring the same ids in (I1).
- `inbox.parked(id)` and `inbox.outgoing(id)` read what a held record has parked and what it has
  not seen delivered yet.

Dropped items, on top of the transfers:

```luau
local drops = createDrops(store, inbox)
local swords = drops.kind({ name = "Bag.item", drop = markDropped, restore = unmark, transfer = handOver })

drops.drop(userId, swords, "sword-00f3", { id = "sword-00f3" })
local taken = drops.pickUp(otherUserId, "sword-00f3")
```

`drop` and `restore` are operations of the game that mark an item as on the ground in its slice and
unmark it; they move no total and no unique item. The debit of `transfer` takes a marked item out.

## What is guaranteed, and by what

| Guarantee | Kept by |
|---|---|
| The debit is durable before the credit (T1) | `send` runs the debit, takes the next sequence number of the pair and adds the outbox entry in one change of memory, so one write. `deliverRound` takes an entry to its target only once a saved write of the source carried it, or the load found it in the key. |
| Delivered exactly once (T3, E2) | `decideDeposit` refuses an entry at or below `applied[source]` and one already in the inbox. `applyDelivery` credits and sets `applied[source]` in one change of memory; `mergeInbox` drops the entry from the inbox in the write that carries both. |
| Strictly in sequence (T3, E2) | `deliverRound` handles the lowest entry of each pair and no other; the next one waits for a confirmed delivery. `sweepOutboxAsync` does the same and stops a pair at the first deposit that is not confirmed. |
| A credit that cannot be applied blocks nothing and loses nothing (T3) | `applyDelivery` parks it in `meta.parked` with `applied` advanced. A credit refused for a reason that passes (value that cannot move, slice held by a transaction, release under way) is not parked: it waits, and its pair with it. |
| Quotas (T3) | `decideDeposit`: entries in an inbox, entries of one sender among them. `send`: entries in an outbox. |
| Bounded memory (T3) | `forgetSent` and `forgetApplied` forget old partners behind `sentFloor` and `appliedFloor`; `decideDeposit` refuses an entry of a forgotten source at or below the floor with `TooOld` and a new source past 200 with `InboxFull` (design 11.3, "Bounded memory"). |
| A burst of transfers does not cost a write each (E6) | `requestSave`: one save request per source at a time, asked again only while an entry is not in the key yet. Six gifts sent in one frame are one write of the source, two at most. |
| A cached value never decides alone (P7) | `deposit` believes a cancel of its transform only when the same pure function decides the same on a fresh read. |
| A unique item is in one place (I1) | The ids a debit takes out are in the entry; `checkCredit` holds the credit to them. |
| A dropped item belongs to a key at every instant (T1) | `drop` marks the item in its slice and lists it in `meta.ground` in one write; nothing leaves the record. `pickUp` is a transfer. `returnDrops` gives every listed item back at the load of its record. |

Conservation is checked where it can be: a credit must raise the totals of its entry by the
amounts the debit took, move no other total, and bring in the unique items the debit took out. A
mismatch is a failure where the game is developed (`report.fail`), a count and a warning where it
is played.

## Local delivery

When the server that delivers also holds the target, the credit goes to the target's memory and
the entry is confirmed by the target's next saved write: no deposit, one write saved.

The code restricts it to a target whose memory is **exactly one entry behind**
(`applied[source] == seq - 1`). Further behind, an earlier entry of the pair sits in the key's inbox
where the target has not read it yet (it was deposited from another server), and a credit given in
memory ahead of it would move `applied` past it: the hole of `Transfer_DepositOutOfOrder`, reached
through memory instead of a deposit. The entry then goes to the key like any other.

## What the modules ask of the core

They know the core only through the host of an instance, `Kura.internal.hostOf(store)`: the plug-in interface
of [`design.md`](design.md), section 11.1, which every module is built on. What the transfers use
of it:

| Member | What it is |
|---|---|
| `register(plugin)` | The plug-in: `merge` for the five zones, `afterSave`, `resolveOnLoad`. `merge` and `afterSave` receive the **snapshot of the save** (`SaveContext.memory`, the zones as they were when the call left), because the inbox is filtered against the `applied` of the snapshot and never against live memory, which may have moved since. |
| `zone`, `setZone` | The zones of a session in memory: they start as the record held them at the load, are replaced as a whole and never changed in place, so the snapshot of a save is free. |
| `apply(session, operation, args, counterpart, origin)` | A named operation applied to the memory of a session, with what it moved: the differences of the totals, the unique ids in and out, and a reason when refused. The counterpart goes to the audit; `origin` is `debit` for the send and `credit` for the delivery, which no `allow` hook is asked about. |
| `sessionOf`, `isHeld`, `canMoveValue`, `ended` | The session this server holds on a record, whether it is still held, the lease check, and a signal when a session ends. |
| `recordOf`, `locate` | The name of a record, `"<kind>/<key>"`, and where it is stored. |
| `saveAsync(session)` | The `saveAsync` of the store, by handle: the outcome of a save whose snapshot is taken after the call. |
| `allow(session, channel)` | The switch of the channel (X1), answered by the switches module when the game loads it. The sender's rate limit (E6) will answer through the same call. |

`Result`, `Pending`, the session handle and what an operation moved are the core's types
(`KuraTypes`); `InboxTypes` keeps what is the module's own.

## What this adds to the design

Proposals for [`design.md`](design.md); none changes a guarantee of the requirements.

1. **`Delivery.uniques`**: the sorted ids of the unique items the debit took, absent when none.
2. **The snapshot of the save in the plug-in interface**, as above, and a signal for the end of a
   session.
3. **Local delivery only when the target is one entry behind.**
4. **A credit refused for now is not parked.** Design 11.3 parks whatever "refuses"; a refusal
   that passes (`NotConfirmed`, `Busy`, `Releasing`, `Closing`, `Closed`, `Limited`, `NotLoaded`) would
   park a gift because a trade held the slice for a second.
5. **`meta.ground`**, the owner zone of the dropped items: item id to the kind and the arguments
   that give it back. The mark in the slice keeps the item among the `uniques`; the zone lets any
   later load return it without knowing the shape of the slice.
6. **What a `Pending` says at the edges**: `unresolved` with `SessionEnded` when the source's
   session ends before a confirmation (the entry, if a saved write carried it, is delivered by the
   next owner), and `unresolved` with `Erased` when the target can never take it (the entry stays
   in the outbox; returning it to its sender is not in version 1).
7. **Sequence numbers are merged as the larger** of the stored and the saved one, in every write
   of the owner, so a number a tool or a restore raised never goes back.

## Proof

### Specs

Next to the files, run by `lune run spec`. The pure functions are tested directly; whatever needs
a session runs on simulated servers (`bench/transfers/runOnStage`), with the bench's fake data
stores, their latency, their read cache and their injected faults.

### Scenarios

```
lune run transfers -- list
lune run transfers -- replay giftThenCrash 4
lune run transfers -- sweep --seeds 40
```

| Scenario | For | Story |
|---|---|---|
| `giftThenCrash` | T1, T3 | A gives coins to B, on the same server or on another, B leaves, and A's server crashes within seconds |
| `lateRedelivery` | E2, T3 | A deposit lands but its call raises and the sender's server dies; the target consumes the gift; hours later the sender comes back and delivers again, and a late copy of the deposit is replayed |
| `inboxFlood` | T3, E6 | Five players flood one absent player past the quota of the inbox, of one sender and of an outbox; the target then comes back |
| `outOfOrderDelivery` | T3, E2 | A run of letters and gifts while most deposits fail, some after landing; the sender leaves mid-way, a sweeper and then its next server finish the job |
| `parkedCredit` | T3 | A gift whose credit the target's server does not declare is parked; what is sent after it still arrives, in order |
| `dropThenDropperCrashes` | T1, I1 | A drops items, B picks one up or not, and the server crashes at once or seconds later |
| `dropReturns` | T1, I1 | Items nobody takes go back to their owner: after the delay, and when the owner leaves and returns |
| `transferSoup` | T1, T3, E2, I1 | Ten minutes of everything on three servers and six players, with failing writes, a freeze and a crash |
| `purgeUnderLoad` | T1, T3 | Twelve players on three servers give to each other for fifteen minutes while each record forgets old partners behind its floors (a window of 300 s), through failed, landed and delayed writes and a crash |

Every run ends the same way: the servers still running release and stop, the frozen ones never
come back, and a fresh server loads every record, lets the transfers finish and releases. The
checks then read the keys:

| Id | Check |
|---|---|
| T1 | No credit is durable without its debit. The ground list of a record agrees with the marks of its bag, and at rest nothing is left on the ground |
| T3 | Every gift, item and letter debited durably is credited exactly once: never twice, never credited while still on its way, never lost. No quota is passed in any committed write. Nothing is on its way at rest |
| E2 | The letters of a pair arrive in the order written |
| I1 | A unique item is in exactly one place, a bag or an entry on its way |
| A6 | A transfer reported as done is in its target's record |
| CHECK | No thread threw, no credit mismatched its debit, every stored profile adds up, the run came to rest |

`bench/transfers/checkTransfers.spec.luau` proves that the checks bite, on states written by hand,
and shows the hole the sequence rule closes: a deposit sent by hand ahead of an earlier one is
credited, the earlier one is refused as applied, and the checker reports its value lost.

### On which host

The scenarios see a `Stage` and nothing else, and the stage puts each server on **the core of the
library**: `createCore` makes an instance with `createStore` over the bench's fake data
stores, and `createNode` builds the transfers and the dropped items on it as a game does. So the
sessions under the modules are the real ones: the three writes, the release request and the
handover, the adopted acquisition, the lanes, the fresh reads, and the zones merged inside
write 2. The stand-in host the modules were first written against is deleted.

### Results

On the core of the library, 30 November 2026.

**Specs.** 347 pass, over the whole repository. Those of the two modules run on servers made by
`createStore`.

**Sweep.** Seeds 1 to 40 of the eight scenarios, 320 runs, 11,616 transfers: no violation, and
nothing on its way at rest in any run.

| Scenario | Transfers | Reported done | Parked | What the runs went through |
|---|---|---|---|---|
| `giftThenCrash` | 120 | 102 | 0 | 44 loads that found a holder and waited |
| `lateRedelivery` | 160 | 75 | 0 | 102 deposits failed; 124 virtual hours |
| `inboxFlood` | 1,004 | 1,004 | 0 | 503 sends refused by the outbox quota, 1,313 deposits refused by an inbox quota |
| `outOfOrderDelivery` | 447 | 140 | 0 | 498 deposits failed, 16 refused by a quota, 212 saves of unknown outcome, 15 failed |
| `parkedCredit` | 240 | 240 | 80 | 80 credits parked |
| `dropThenDropperCrashes` | 44 | 30 | 0 | 80 loads that waited for the dead server's lock |
| `dropReturns` | 40 | 40 | 0 | 40 pick-ups refused, the dropper gone |
| `transferSoup` | 9,561 | 9,357 | 0 | 1,080 deposits failed, 116 refused by a quota, 3,449 saves of unknown outcome, 55 sessions lost to another server, 316 sends refused as not confirmed |

"Reported done" is below "transfers" where a story kills or releases the source before the
confirmation: such a transfer settles as unresolved, or never settles on a server that died, and is
delivered by the next owner of the source.

**Mutation.** Done on the stand-in host the modules were first written against, not on the core:
27 hand-made mutants of the two modules, each one changed line, run against the specs and an
8-seed sweep. 23 were caught at once, and the 4 that survived each showed a missing test, which
exists now (a pair that stays in order behind a credit refused for now, a message refused while
value cannot move, an outbox delivered by the load, a pick-up that races the release of the
dropper). The list was made by hand and was not kept as files, so it has not been run again on
the core.

**What these numbers do not say.** They are numbers of a simulation: the fake data stores, with
their latency, their read cache and their injected faults. Nothing here has run in Roblox. The main
bench (`lune run bench -- sweep --adapter kura`) sends the gifts and the chest deposits of
its test game through `inbox.send` too; its trades are still made by hand, as long as the core has
no transaction.

## Left to do

- **Mutants on the core**: a kept list of mutants of the two modules and of the plug-in interface,
  run against the specs and a short sweep.
- **Gifts and deposits of the main bench through `inbox.send`**, once the adapter interface of the
  bench has a transfer.
- **The tool `tools/sweepOutbox`** over Open Cloud. The function exists (`sweepOutboxAsync`); the tool
  that reads a list of keys does not.
- **Support orders** (X4) to apply a parked credit, and the return of an entry to its sender when
  the target is erased (not in version 1): today such an entry stays in the outbox and its
  `Pending` is unresolved.
- **The per-player rate limit** (E6) behind `allow`. The switch of a channel (X1) is answered by
  the switches module; no scenario runs the two modules together yet.
- **`sent` and `applied` keep one number per partner for ever.** A record that trades with ten
  thousand others keeps ten thousand numbers; the size limit of the record is the only bound.
- **Parameters**: the quotas, the retry delays and the delay before a dropped item returns are the
  starting values of design 5.2. The bench has to fix them.
- **A scenario for a world record** (T4). One spec covers the deposit into a record no server
  holds for long and the short session that applies it; no story does.
