# Transfers and dropped items

The two modules under `src/modules/inbox` and `src/modules/drops`: what they guarantee, how a game
uses them, what they ask of the core, and how they are proved. The protocol is the one of
[`design.md`](design.md), section 11.3; this page says what the code added to it and where it
stands. The requirement ids (T1, T3, E2, I1) are those of [`requirements.md`](requirements.md).

## What a game writes

```luau
local inbox = createInbox(host)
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
local drops = createDrops(host, inbox)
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
| Strictly in sequence (T3, E2) | `deliverRound` handles the lowest entry of each pair and no other; the next one waits for a confirmed delivery. `sweepOutbox` does the same and stops a pair at the first deposit that is not confirmed. |
| A credit that cannot be applied blocks nothing and loses nothing (T3) | `applyDelivery` parks it in `meta.parked` with `applied` advanced. A credit refused for a reason that passes (frozen record, slice held by a transaction, release under way) is not parked: it waits, and its pair with it. |
| Quotas (T3) | `decideDeposit`: entries in an inbox, entries of one sender among them. `send`: entries in an outbox. |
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

They know the core only through `InboxTypes.Host`. The core has none of it yet, so it is the list
of what a core adapter must provide:

| Member | What it is |
|---|---|
| `register(plugin)` | The plug-in interface of design 11.1. Two things are added to it: `merge` and `afterSave` receive the **snapshot of the save** (`SaveContext.memory`, the zones as they were when the call left), because the inbox is filtered against the `applied` of the snapshot and never against live memory, which may have moved since. |
| `zone`, `setZone` | The zones of a session in memory: they start as the record held them at the load, are replaced as a whole and never changed in place, so the snapshot of a save is free. |
| `apply(session, operation, args)` | A named operation applied to the memory of a session, with what it moved: the differences of the totals, the unique ids in and out (`OperationTypes.Outcome` of the core), and a reason when refused. |
| `sessionOf`, `isHeld`, `exitsOpen`, `ended` | The session this server holds on a record, whether it is still held, the lease check, and a signal when a session ends. |
| `recordOf`, `locate` | The name of a record, `"<kind>/<key>"`, and where it is stored. |
| `save(session)` | `saveAsync`. |
| `allow(session, channel)` | Optional: the switch of the channel and the sender's rate limit (E6, X1). |

`Result` and `Pending` are declared in `InboxTypes` under the shapes of design 9.1 until the core's
public types have `Pending`.

## What this adds to the design

Proposals for [`design.md`](design.md); none changes a guarantee of the requirements.

1. **`Delivery.uniques`**: the sorted ids of the unique items the debit took, absent when none.
2. **The snapshot of the save in the plug-in interface**, as above, and a signal for the end of a
   session.
3. **Local delivery only when the target is one entry behind.**
4. **A credit refused for now is not parked.** Design 11.3 parks whatever "refuses"; a refusal
   that passes (`Frozen`, `Busy`, `Releasing`, `Closing`, `Closed`, `Limited`, `NotLoaded`) would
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

The scenarios see a `Stage` and nothing else. Today the stage puts each server on the **stand-in
host** of `bench/standin`: sessions with an epoch, a revision and a local lease, the takeover of a
holder that stays still, and the zones of every plug-in merged in each save. It is not the core
and proves nothing about it. **On the core the scenarios are pending**: the core's adapter exists
in its own branch, and it cannot host a plug-in until the core has the interface listed above. The
day it does, `createNode` builds its host from the core, and the stories and the checks stay as
they are.

### Results

On the stand-in host, 30 November 2026.

**Specs.** 194 pass. 69 of them are new: 56 next to the files of `src/modules`, 4 for the stand-in
host, 9 for the scenarios and their checks.

**Sweep.** Seeds 1 to 40 of the eight scenarios, 320 runs, 11,161 transfers: no violation, and
nothing on its way at rest in any run.

| Scenario | Transfers | Reported done | Parked | What the runs went through |
|---|---|---|---|---|
| `giftThenCrash` | 120 | 99 | 0 | 44 loads that found a holder and waited |
| `lateRedelivery` | 160 | 79 | 0 | 105 deposits failed; 124 virtual hours |
| `inboxFlood` | 1,004 | 1,004 | 0 | 503 sends refused by the outbox quota, 1,336 deposits refused by an inbox quota |
| `outOfOrderDelivery` | 447 | 129 | 0 | 480 deposits failed, 12 refused by a quota, 237 saves of unknown outcome |
| `parkedCredit` | 240 | 240 | 80 | 80 credits parked |
| `dropThenDropperCrashes` | 44 | 29 | 0 | 80 loads that waited for the dead server's lock |
| `dropReturns` | 40 | 40 | 0 | 40 pick-ups refused, the dropper gone |
| `transferSoup` | 9,106 | 8,880 | 0 | 982 deposits failed, 85 refused by a quota, 3,479 saves of unknown outcome, 75 sessions lost to another server, 828 sends refused as frozen |

"Reported done" is below "transfers" where a story kills or releases the source before the
confirmation: such a transfer settles as unresolved, or never settles on a server that died, and is
delivered by the next owner of the source.

**Mutation.** 27 mutants of the two modules, each one changed line: a check removed, a mark not
written, an entry not removed, a confirmation not waited for. Each was run against the specs and
an 8-seed sweep. 23 were caught at once. The 4 that survived each showed a test that was missing,
and has it now:

| Mutant | Why it survived | Test added |
|---|---|---|
| every entry of a pair is tried in one pass | the delay after a failed deposit also holds the pair back, except when the first entry is refused *for now* by a target held on the same server: the next one then went to the key ahead of it | a pair stays in order behind a credit refused for now |
| `send` does not check the lease | the debit of a gift is refused as frozen by the core anyway; a message has no such debit | a message is refused like a gift while value is frozen |
| the outbox found at a load is not delivered at once | the next save of the new owner delivers it, up to a renewal period later | an outbox is delivered by the load |
| a pick-up does not check that the dropper's session is the one that dropped | the end of a session already clears the ground; the release in flight was not tried | a pick-up that races the release of the dropper |

Run again with those tests, all 27 are caught. A hand-made list is not a mutation tool: it says
the tests bite where a hole was thought of.

**What these numbers do not say.** They are numbers of the modules on the stand-in host. The
session protocol under them is a simplified one, with no release request, no adopted acquisition
beyond the plain case, and none of the core's lanes. The same sweep has to pass on the core before
T1, T3 and I1 are called kept.

## Left to do

- **Host on the core**, once it has the plug-in interface: `createNode` builds its host from the
  core's adapter, and the sweep and the mutants run again.
- **The tool `tools/sweepOutbox`** over Open Cloud. The function exists (`sweepOutbox`); the tool
  that reads a list of keys does not.
- **Support orders** (X4) to apply a parked credit, and the return of an entry to its sender when
  the target is erased (not in version 1): today such an entry stays in the outbox and its
  `Pending` is unresolved.
- **`allow`**: the switches of the channels (X1) and the per-player rate limit (E6) are asked of
  the host and wired to nothing yet.
- **`sent` and `applied` keep one number per partner for ever.** A record that trades with ten
  thousand others keeps ten thousand numbers; the size limit of the record is the only bound.
- **Parameters**: the quotas, the retry delays and the delay before a dropped item returns are the
  starting values of design 5.2. The bench has to fix them.
- **A scenario for a world record** (T4). One spec covers the deposit into a record no server
  holds for long and the short session that applies it; no story does.
