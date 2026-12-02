# Sessions and the lease

A **session** is one server's hold on one record, from the moment it acquires the record to the moment it releases or loses it. Only the server that holds a record writes the data the record owns. This page explains how that hold is kept, handed over and lost, in the words a game developer needs; the exact protocol is in [the design](../design.md#7-the-session-protocol).

## What is stored in the key

All the slices of a player live in one DataStore key, next to a small header the library keeps:

| Field | What it is for |
|---|---|
| owner and **epoch** | which session holds the record, and a number that goes up every time ownership changes hands. It never goes down, even when the record is released. |
| **renewal counter** | goes up at every renewal of the holder: the sign of life another server watches. |
| **revision** and `lastSession` | the number of this session's last write, so a late copy of an older write is recognised and cancelled, and a save that returned an error can be recognised later as having landed. |
| release request | written by a server that wants the record, naming the session it targets. |

Every write of a record is an `UpdateAsync` whose transform checks the owner and the epoch, and cancels if either changed. `SetAsync` is never used on a record. So a server that lost a record cannot write it, whatever it believes: this is the **storage fence**.

## What the library stores in your record

A key holds 4 MiB, measured as the length of its JSON. Your slices live in `data`; everything else is the library's. Measured with `lune run overhead` ([bench](../bench.md#record-overhead)), the exact JSON length the data store counts:

| Record | The library's share | Of 4 MiB |
|---|---:|---:|
| Fresh: a game that uses the core only, a player's first load | 456 bytes | 0.011 % |
| Typical: core, receipts, inbox and orders, after an hour with 3 purchases, 2 gifts sent, 2 received and one support order | 739 bytes | 0.018 % |
| Worst: every module on and every bound full | 158 KiB | 3.8 % |

**So the library takes at most about 158 KiB of your 4 MiB**, and less than a kilobyte in a record that has nothing waiting. Every field has a bound; none grows with time or with the number of players a record ever dealt with. The largest parts of the worst case are the orders: 100 waiting, each up to the 500 bytes an order may take (54 KB), and the ids of the last 500 done (21 KB); then 200 markers of the longest name (23 KB) and the last 500 purchase ids, the refund window (19 KB). A game that does not turn on the orders module never pays for them. The transfers remember the 200 sources a record heard from in the last 30 days and the 20 targets it sent to last, and forget the others behind a floor that keeps a forgotten transfer from applying twice ([design 11.3](../design.md#113-inbox-and-transfers-t1-t3-t4), "Bounded memory").

Every field, who writes it, and why it is there. A field is absent while it is empty, so a record pays only for what it uses.

| Field | Written by | What it holds | Bound | Needed by | Absent |
|---|---|---|---|---|---|
| `format` | core | the record format, 2 | one number | S1, S2 | never |
| `meta.owner` | core | the session that holds the record, the epoch, the renewal counter | one entry, about 90 bytes | P1, P3, P4 | never (no `sessionId` while nobody holds it) |
| `meta.lastSession` | core | the session and revision of the owner's last write | one entry, about 80 bytes | E1 | before the first owner write |
| `meta.written` | core | who made the last write: build, server, place, time, whether the owner | one entry, about 125 bytes | I5, A20 | never |
| `meta.clock` | core | the count of sessions, the holder, the service's stamp of the last owner write | one entry, about 160 bytes | A31, A20 | never once a player loaded it |
| `meta.release` | core | a request to the holder to save and release | one entry, about 125 bytes | P4 | while no server asks |
| `meta.versions` | core | the migration version of each slice | one number per slice | S2, S3 | while no slice has a migration |
| `meta.codecs` | core | the codec version of each slice | one number per slice | S4 | while no slice has a codec |
| `meta.erased` | core | when the record was erased | one number | X5 | unless erased |
| `meta.markers` | core, on the first marker declared | once-only grants and when each was set | 200, names of 100 characters at most; one more is refused with `TooMany` | A26 | while no marker applied |
| `meta.index` | core, with `kinds` | the player's slots, with state and order | `maxSlots`, 5 by default | N7, N8 | while no slot |
| `meta.members` | core, with `kinds` | in a world record only: its members | `maxRecords`, 50 by default | N7, N8 | always in a profile |
| `meta.receipts` | receipts | purchase ids granted, with their order of arrival | 500, about 39 bytes each | T5, T6 | before the first purchase |
| `meta.sent` | inbox | per target record, the last sequence number sent | the targets of the outbox and the 20 most recent others, about 37 bytes each | T1, T3 | before the first transfer |
| `meta.sentFloor` | inbox | the highest number `sent` forgot | one number | T3 | while `sent` forgot nothing |
| `meta.applied` | inbox | per source record, the last sequence number applied | 200 sources heard from in the last 30 days, about 37 bytes each | T1, T3 | before the first transfer |
| `meta.appliedFloor` | inbox | the highest number `applied` forgot: a forgotten source's entry at or below it is refused | one number | T3 | while `applied` forgot nothing |
| `meta.outbox` | inbox | transfers debited, not yet acknowledged | 20, about 90 bytes plus the arguments | T1, T3 | while nothing is on its way |
| `meta.inbox` | inbox | transfers deposited by other servers, not yet applied | 100, 10 per sender, about 90 bytes plus the arguments | T3 | while nothing waits |
| `meta.parked` | inbox | transfers whose credit refused, kept for support | 50; past it a refused credit waits in the inbox | T3 | while no credit refused |
| `meta.orders` | orders | orders placed by tools, not yet applied | 100, 10 per sender, 500 bytes each | X4, T3, T6 | while no order waits |
| `meta.ordersDone` | orders | ids of the orders done | 500, about 43 bytes each | T3 | before the first order |
| `meta.ordersRefused` | orders | a summary of each refused order: kind, sender, operation, reason, time | 50, about 140 bytes each | X4 | while none refused |
| `meta.hold` | orders | the order that holds the record | one entry | X4 | while no hold |
| `meta.tx` | transactions | the prepared transaction, the last outcomes, their count | one transaction, 20 outcomes | T2 | before the first transaction |
| `meta.giftIntents` | gifts | per gift product, the receiver chosen before the prompt | one per gift product | A33 | while no gift is being bought |
| `meta.passes` | game passes | the passes whose good was granted | one per pass | T7 | before the first pass |
| `meta.ground` | drops | the record's items lying on the ground | 50, one more refused with `TooMany`; each back after 300 s | T1, I1 | while nothing is on the ground |
| `meta.shared.<kind>` | shared | per shared kind, the writer id, the next sequence number and the intents | one per kind, 20 intents | P6 | before the first `applyFor` on the kind |

The list is the one in `bench/overhead/RecordFieldsFormat.luau`, and a spec fails when the code writes a zone the list does not have. ProfileStore, for comparison, keeps about 310 bytes in a fresh profile and 435 with the purchase-id list its guide puts in `Data` ([comparison](../comparison.md#what-each-keeps-in-a-record)).

## Saves and renewals are one write

A held record is written every renewal period (10 seconds to start with; the bench fixes the final value). That write carries the current data and increases the renewal counter. A profile with nothing changed still writes, because the counter is its sign of life. One consequence matters to a game: **the most a crashed server can lose is one renewal period of play.**

Every save says what happened to it, with one of four outcomes:

| Outcome | Meaning |
|---|---|
| `Saved` | The write is in the key. |
| `NotOwned` | Another server holds the record. Nothing was written, and this session ends (`sessionLost`). |
| `Failed` | The write cannot have landed: refused before it left, or refused by the service. It is retried at once with back-off, not at the next period. |
| `Unknown` | The call raised with anything else, or never answered. The write may have landed; the next write finds out, from `lastSession`, and fires `saveResolved`. |

## The lease

The storage fence stops a stale server from *writing*. It does not stop it from *handing out value from memory*: answering a purchase, giving an item to another player, until it hears it lost the record. That is what the **lease** is for.

The lease is a duration on the holder's own clock. It starts from a time read **before** a save is sent, and only if that save answers `Saved`. The holder stops letting value out a margin before the lease ends (25 seconds after its last confirmed save, with the starting values). The check is made at the moment of each call that would let value out, never by a timer, so a server that wakes from a pause cannot move value before any of its threads acts.

Durations are measured with two local clocks (`os.clock` and `os.time`), and the holder takes the larger of the two: if one stopped while the server was frozen, the other still shows the gap. No date written by one server is ever compared with the clock of another.

## Changing server

When a player joins server B while server A still holds their record:

1. B writes a **release request** in the key, naming A's session.
2. A's next write sees the request. A stops value moving at once, then saves and releases in one write.
3. B, polling with reads that bypass the read cache, sees a free record and acquires it with a new epoch.

If A is dead (crashed, or frozen for good), B waits until the renewal counter stayed unchanged for the lease plus a margin (35 seconds at the default period), measured on **B's own clock**, from the moment its observation returned. B then takes the record only if the stored owner is still exactly the one it observed. A live holder renews every period (10 seconds by default, the option [`renewSeconds`](../reference/options.md#renewseconds)) and stops letting value out five seconds before its lease of three periods ends, so it is never taken: the counter moves before B's wait ends. The holder writes its lease in the record, and B waits the longer of its own and that one, so servers of two periods, during an update, never take from each other early.

A load that cannot finish within its bound (90 seconds at the default period, 60 seconds past the lease of the holder it waits for) gives up: the arriving player is sent away with a message, and nothing was written but the request. A failed load never writes a default over existing data.

Rejoining the **same** server is handled locally: a new load waits for the release already in flight instead of asking the service who holds the record.

## Where a record stands

`store.state(id)` tells a script where the record of an id stands on this server, with no request: `"None"` (no session here: never loaded, or released), `"Loading"`, `"Held"`, `"Teleporting"` or `"Releasing"`. While it is loading, the second answer says what the load waits for: `"Reading"` the key, `"Waiting"` while another server holds the record (step 2 above), or `"Resolving"` once it is taken, until `loaded` fires. A loading screen can show "waiting for your other server" from it:

```lua
local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(player.UserId)
if state == "Loading" and phase == "Waiting" then
    showMessage(player, "Saving your data on your previous server...")
end
```

Annotate the local: the old type solver turns the literals a call answers into `string` in a local with no annotation.

When a session ends, `released` says how its last write ended and why the session ended: `"Left"`, `"Released"`, `"Shutdown"`, `"Teleported"`, `"Requested"` (another server asked for the record), `"Replaced"`, `"Erased"` or `"LoadStopped"`. The `beforeSave` hooks get the same reason on the last save, so a game can, for example, close a round only on a real departure:

```lua
store.beforeSave(function(id, last, reason)
    if last and reason ~= "Teleported" then
        store.apply(id, endRound)
    end
end)
```

A game that binds its players itself releases a player who left with `releaseAsync(session, "Left")`.

## Outages

When DataStore calls fail, sessions stay held: nobody is kicked and updates continue in memory. Saves are retried with jitter. Value cannot move until a save lands again (see [When value can move](moving-value.md)). When the service returns, the first `Saved` lets value move again; if another server took the record meanwhile, the answer is `NotOwned`, the session ends, and the progress made on the cut-off server is the only thing lost.

No record is ever treated as dead because nothing was written for a long time. After an outage of an hour, a taker still has to watch the holder stay still, so a release that was pending cannot be overtaken by a load starting from older data.

## Time away and offline earnings

A game that pays for the time a player was away (offline earnings), or that gives a reward once a day, needs a duration that two servers agree on. A server's `os.time` is not one: the clocks of two Roblox servers differ, by seconds and sometimes by much more, and a date one server wrote compared with another server's clock gives a gap that is wrong by their difference. So the library measures the time away with the clock of the **data store service**, which stamps every write of a key (`UpdatedTime`) and its creation (`CreatedTime`).

`store.info(id)` gives, for the session this server holds:

| Field | What it is |
|---|---|
| `created` | when the key was created, on the service's clock |
| `loaded` | the service's stamp of the write that took the record for this session |
| `lastOwnerWrite` | the service's stamp of the last save of the player's previous session |
| `awaySeconds` | `loaded - lastOwnerWrite`, never below 0: two stamps of one key by one clock |
| `sessions` | the player sessions the record had, this one included |

How the last owner write is known: every save of a player's session marks itself as the owner's (`written.owner`), and **every write of the library, whoever makes it, starts by copying the stamp of the value it replaces into the record when that value was an owner's** (the fold, design 29.5). The stamp of a release therefore enters the record at the next write: a gift deposited in the inbox while the player is away, an order of support, or the next load. A deposit is not an owner write, so it never shortens the time away.

**The bound.** The time away is never under the true time between the player's last save and the load, and over it by **one renewal period at most** (10 seconds): when a server crashes, the last renewal that landed is the last owner write, at most one period before the crash. A save that keeps failing before a crash widens the gap by as long as it failed.

**When there is no time away.** `awaySeconds` is `nil`, never a guess, on the first session of a record, for a tool's quiet load, in the `unlocked` mode (which takes no record), and in a view. The game's code for "no time away" is the code of a first visit: pay nothing. A tool's quiet session (support, a reset) never counts as a session and never shortens the time away of the next player load.

**Paying once.** The time away belongs to the session: each session is told its own, measured from the end of the session before, so paying it at every load pays every second once. The recipe [Offline earnings](../guides/recipes.md#offline-earnings) does it in a few lines. A payment made at the load reaches the key with the first save, like any change: a crash before that save loses it, and the next load has no time away to pay (the crashed session never saved as owner), so the player is never paid twice.

Never compute a duration from `os.time` and a date stored in the record, and never from `written.at`, which is a date for people.

## The read cache

A Roblox server that read a key is served that value again for a few seconds, and the first run of an `UpdateAsync` transform can see it too. A commit is still safe, because the service runs the transform again on the current value. But a *cancel* is only an opinion about the cache, so the library confirms on a fresh read anything that would end something: a session lost, a load refused. Measured on the real service; see [Requirements, section 0](../requirements.md#0-platform-constraints).
