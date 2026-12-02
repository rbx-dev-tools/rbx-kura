# Compared with ProfileStore

ProfileStore is the library most Roblox games use, and the one this library has to beat. Before writing a line of the core, the simulation of Roblox servers that tests this library was run against ProfileStore 1.0.3 as patched by Scribe (which adds save outcomes and an awaited save for receipts). This page summarises that run; the full tables and the seeds to replay are on the [Internals](internals.md) page.

!!! info "Read these numbers as a simulation"
    Forty runs of each scenario, with ProfileStore's own auto-save of 300 seconds and with 60 seconds, a setting games commonly use. They come from a simulation, not from live servers, and from an earlier version of the simulated data store: read them as the shape of each risk, not as exact counts. The right column of the tables says what this library is built to do; its own measured tables will replace it once its timings are final.

## What ProfileStore gets right

In 1,680 runs, ProfileStore with Scribe's patches never broke these:

- **No save by a server that did not hold the profile.** After a profile was taken and then released, the old holder's save found no lock and wrote nothing.
- **Saved means in the data store**, even with writes that landed while the call raised.
- **No receipt granted twice, none lost**, relying on Scribe's `SaveAwait`.
- **Shutdown with fifty players** finished in about five seconds and lost nothing.
- **No load ever wrote over data it had failed to read.**
- **Changing server, quick rejoins, a release that landed but raised**: no loss.

The library keeps every one of these and takes several ideas from ProfileStore directly: the session lock stored with the data, and the purchase id kept in the profile.

## Where it leaves holes

| What happens | ProfileStore, 300 s | 60 s | This library, by design |
|---|---|---|---|
| A server that lost the player without knowing it keeps serving them (a lost message) | up to 236 s, in 34 runs of 40 | up to 11 s, in 6 runs | Value stops moving 25 s after the last confirmed save, checked at each call, so a server that lost the player never hands value out. |
| A frozen server resumes and lets value out | value leaked in 24 runs of 40 | 19 runs | How long the server may still hand out value is checked at each call, from two local clocks: a server that wakes up cannot move value before any of its code runs. |
| A live server that cannot write loses its players | up to 397 s of progress lost | 239 s | A player is only taken from a server that stopped saving for 35 s, measured on the other server's own clock. A live server keeps its players; their coins and items stay put until it saves again. |
| Clocks of two servers far apart | a live server's player taken at once in 9 runs of 40 | 8 runs | No date is ever compared between servers. |
| A crash | up to 270 s of play lost | 62 s | A save every 10 s (starting value): a crash loses at most one period. |
| Writes failing for fifteen minutes, then a crash | up to 731 s lost | 419 s | A failed save is retried at once with back-off, not at the next period. |
| A one-hour outage, then players come back | up to 1516 s lost | 1620 s | No player's data counts as abandoned because nothing was written for a long time. |
| Taking a player from a crashed server | 46.7 s | 46.7 s | 35 s with the starting values. |
| A release that landed: was it saved? | never reported saved (591 of 591) | the same | The library recognises a save that landed and raised. |

## Transfers

ProfileStore offers nothing for value that moves between two profiles or between a profile and another key, so a game does it by hand: it changes both profiles in memory, and each is saved on its own schedule. Whenever one side is saved and the other is lost, the transfer is half durable: coins or an item exist twice, or are gone.

In the simulation's test game, a gift followed by a crash duplicated a gift in 39 runs of 40 (37 with 60 s). A shorter auto-save divides those counts by about three and does not remove them. This is not a defect of ProfileStore's own writes, which are correct in every run; it is what a game that moves value is exposed to during the library's loss windows.

This library's [transfers module](modules/transfers.md) puts the debit and an outgoing entry in the same write of the sender, then delivers the credit exactly once. On the same scenarios it showed no loss and no duplicate in 320 runs.

## What each keeps in a record

Measured as the JSON length a data store counts; ProfileStore's profile is built from its code, with the purchase-id list its guide keeps in `Data`.

| Record | ProfileStore | This library |
|---|---:|---:|
| Fresh, a player's first load | 310 bytes | 445 bytes |
| Typical, after an hour with 3 purchases (and, for this library, gifts and an order) | 435 bytes | 714 bytes |
| Worst, every bound full | 7.4 KiB (100 purchase ids, 100 global updates) | 431 KiB, 10.5 % of a key |

Both take less than a kilobyte of a typical record. The 135 bytes more of a fresh record say who wrote last and when, by the data store's clock, which ProfileStore does not keep: they are what lets the library recognise a save that landed and measure the time a player was away. The worst cases differ because this library bounds what ProfileStore leaves to the game: transfers, support orders, refunds and once-only grants live in its zones with a stated bound each, where a ProfileStore game keeps its own in `Data`, with whatever bound it chose.

## The 60-second setting, in one line

A shorter auto-save shrinks every window bounded by the save interval (crash loss from 270 s to 62 s, stale holder from 236 s to 11 s) at the price of five times as many saves, and changes nothing that is not bounded by it: the takeover of a live holder that cannot write, the long outage, and transfers.
