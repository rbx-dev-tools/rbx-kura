# Compared with ProfileStore

ProfileStore is the library most Roblox games use, and the one this library has to beat. Before writing a line of the core, the bench was run against ProfileStore 1.0.3 as patched by Scribe (which adds save outcomes and an awaited save for receipts). This page summarises that run; the full tables, the seeds to replay and the checks on the numbers are in [Baseline, ProfileStore](bench-baseline.md).

!!! info "Read these numbers as a simulation"
    Seeds 1 to 40 of each scenario, two configurations: ProfileStore's own auto-save of 300 seconds, and 60 seconds, a setting games commonly use. About 570 hours of simulated time. These numbers predate the fake DataStore's alignment on the real service (read cache, budgets), and a four-seed rerun shows the same picture with different counts: the forty-seed tables should be rerun before they are compared with anything. None of them has been checked on real servers.

## What ProfileStore gets right

In 1,680 runs, ProfileStore with Scribe's patches never broke these:

- **No write by a server that did not hold the record** (P1). After a record was taken and then released, the old holder's save found no lock and wrote nothing.
- **Saved means on the key** (E1), even with writes that landed while the call raised.
- **No receipt granted twice, none lost** (E2, T5), relying on Scribe's `SaveAwait`.
- **Shutdown with fifty players** finished in about five seconds and lost nothing (E4).
- **No load ever wrote over data it had failed to read** (E5).
- **Changing server, quick rejoins, a release that landed but raised**: no loss.

The library keeps every one of these and takes several ideas from ProfileStore directly: the session lock stored in the record, and the purchase id kept in the profile.

## Where it leaves holes

| What happens | ProfileStore, 300 s | 60 s | This library, by design |
|---|---|---|---|
| A server that lost the record without knowing it keeps serving it (`lostReleaseMessage`) | up to 236 s, in 34 seeds of 40 | up to 11 s, in 6 seeds | Value stops moving 25 s after the last confirmed save, checked at each call. The stale-serving window must be zero. |
| A frozen server resumes and lets value out (`frozenServer`) | value leaked in 24 seeds of 40 | 19 seeds | The lease is computed at the call, from two local clocks: a woken server cannot move value before any thread acts. |
| A live server that cannot write loses its players (`serverLosesDataStore`) | up to 397 s of progress lost | 239 s | A record is only taken from a holder whose renewal counter stayed still for 35 s on the taker's own clock. A live holder keeps its players, frozen. |
| Clocks of two servers far apart (`clockSkew`) | a live holder's record taken at once in 9 seeds of 40 | 8 seeds | No date is ever compared between servers. |
| A crash (`serverCrash`) | up to 270 s of play lost | 62 s | Saves and renewals are one write every 10 s (starting value): a crash loses at most one period. |
| Writes failing for fifteen minutes, then a crash (`repeatedSaveFailures`) | up to 731 s lost | 419 s | A failed save is retried at once with back-off, not at the next period. |
| A one-hour outage, then players come back (`dataStoreOutage1Hour`) | up to 1516 s lost | 1620 s | No record counts as dead because nothing was written for a long time. |
| Taking the record of a crashed server | 46.7 s | 46.7 s | 35 s with the starting values. |
| A release that landed: was it saved? | never reported saved (591 of 591) | the same | `lastSession` in the record recognises a write that landed and raised. |

## Transfers

ProfileStore offers nothing for value that moves between two profiles or between a profile and another key, so a game does it by hand: it changes both profiles in memory, and each is saved on its own schedule. Whenever one side is saved and the other is lost, the transfer is half durable: coins or an item exist twice, or are gone.

In the bench's test game, `giftThenCrash` duplicated a gift in 39 seeds of 40 (37 with 60 s). A shorter auto-save divides those counts by about three and does not remove them. This is not a defect of ProfileStore's own writes, which are correct in every run; it is what a game that moves value is exposed to during the library's loss windows.

This library's [transfers module](modules/transfers.md) puts the debit and an outgoing entry in the same write of the sender, then delivers the credit exactly once. On the same scenarios, on a stand-in for the core, it showed no violation in 320 runs ([Transfers, proof](transfers.md#results)).

## What each keeps in a record

Measured as the JSON length a data store counts, with `lune run overhead` ([bench](bench.md#record-overhead)); ProfileStore's record is built from its code, with the purchase-id list its guide keeps in `Data`.

| Record | ProfileStore | This library |
|---|---:|---:|
| Fresh, a player's first load | 310 bytes | 445 bytes |
| Typical, after an hour with 3 purchases (and, for this library, gifts and an order) | 435 bytes | 714 bytes |
| Worst, every bound full | 7.4 KiB (100 purchase ids, 100 global updates) | 431 KiB, 10.5 % of a key |

Both take less than a kilobyte of a typical record. The 135 bytes more of a fresh record are `lastSession`, the writer of the last write and the service's clock, which ProfileStore does not keep. The worst cases differ because this library bounds what ProfileStore leaves to the game: transfers, support orders, refunds and once-only grants live in its zones with a stated bound each, where a ProfileStore game keeps its own in `Data`, with whatever bound it chose.

## The 60-second setting, in one line

A shorter auto-save shrinks every window bounded by the save interval (crash loss from 270 s to 62 s, stale holder from 236 s to 11 s) at the price of five times as many saves, and changes nothing that is not bounded by it: the takeover of a live holder that cannot write, the long outage, and transfers.

## The comparison still to make

The core runs on the same bench as a third adapter (`--adapter playerdata`). Its own forty-seed tables, on the realigned fake and next to a rerun of these baselines, will be published here once the protocol's parameters are fixed. Until then the right column states what the design is built to do, not a measured result.
