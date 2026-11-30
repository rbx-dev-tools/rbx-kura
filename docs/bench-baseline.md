# Baseline: ProfileStore in the bench

The first run of the bench (`docs/bench.md`), against the library most Roblox games use:
ProfileStore 1.0.3 as patched by Scribe (`bench/reference/profilestore`, see `THIRD-PARTY.md`). These
are the numbers our own library has to beat, on the scenarios it will be held to.

- **Bench commit**: `2fa0c1d`. **Seeds**: 1 to 40 of each scenario. **Runtime**: Lune 0.10.4.
- **Two configurations**, side by side: the library's own `AUTO_SAVE_PERIOD` of 300 seconds
  (adapter `profilestore`), and 60 seconds (adapter `profilestore-60`,
  `ProfileStore.SetConstant("AUTO_SAVE_PERIOD", 60)`, everything else unchanged), a setting games
  commonly use.
- 2 x 840 runs, about 570 hours of simulated time, in under nine minutes.
- To reproduce: `lune run bench -- sweep --seeds 40 --adapter profilestore` (or `profilestore-60`);
  one run: `lune run bench -- replay <scenario> <seed> --adapter <adapter>`.

**These numbers predate the fake's alignment on the real service.** Since the first conformance run
(`docs/bench.md`, open questions), the fake has a read cache, budgets drawn at the commit, a larger
start-up budget and no per-key throughput limit, which changes the interleavings of every seed. A
four-seed sweep before and after shows the same picture (the scenarios that were clean stay clean,
the same requirement ids are breached in the others, P1 never), with counts and durations that
differ, sometimes by a lot at that sample size (`soup`: slowest load 90 s then 163 s, 2 failed loads
of 276 where there were none). The forty-seed tables below have not been rerun and should be before
they are compared with anything.

This is a simulation. Every number below is what the model of `docs/bench.md` gives, with its
limits; none has been checked on real servers yet.

## How to read the tables

- **Violations** are counted over the forty seeds, by requirement id, with the number of seeds in
  which each id was breached at least once.
- **P1, E1, E2, E4, E5, P4, T5 never appear**: ProfileStore breached none of them in any run.
- **T1, T4 and I1 come from the test game, moving value between two keys by hand.** ProfileStore
  offers nothing for a transfer between two profiles or between a profile and another key, so the
  game does what a normal game does: it changes both profiles in memory (a gift), or debits the
  profile in memory and writes the other key (a deposit, a dropped item picked up by someone else).
  Each profile is then saved on its own schedule. Whenever one side is saved and the other is lost
  (a crash, a session taken over with the progress since its last save), the transfer is half
  durable: coins or an item exist twice, or are gone. ProfileStore's own writes are correct in
  every one of these runs; what the counts measure is how much a game that moves value is exposed
  during the library's loss windows.
- **P2** counts the gifts, drops and deposits that a server let through after it had stopped being
  the holder of the record. The bench assumes the worst there: as long as a server believes a
  player present, the game keeps acting on the profile.
- **Stale window**: the seconds a server went on serving a record another server had taken, frozen
  time not counted. Max and median are over the forty seeds, of the longest window of each seed.
- **Data lost**: seconds of play the real player had seen and that the next load, or the final
  state, did not have. Max and median over the seeds, of the worst loss of each seed.

## Results, 300 s and 60 s side by side

| Scenario | Violations, 300 s | Violations, 60 s | Stale window max / median (s), 300 s | 60 s | Data lost max / median (s), 300 s | 60 s |
|---|---|---|---|---|---|---|
| changeOfServer | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| rapidRejoinSameServer | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| rejoinOldPlayerReferenced | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| releaseWrittenButErrored | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| serverCrash | I1 x113 (31 seeds), T1 x302 (39 seeds), T4 x511 (40 seeds) | I1 x32 (20 seeds), T1 x100 (38 seeds), T4 x169 (39 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 269.7 / 136.4 | 62.5 / 44.1 |
| frozenServer | I1 x61 (24 seeds), P2 x30 (24 seeds), T1 x342 (38 seeds), T4 x255 (38 seeds) | I1 x37 (22 seeds), P2 x23 (19 seeds), T1 x110 (33 seeds), T4 x94 (33 seeds) | 2.5 / 0.2 | 0.3 / 0.2 | 262.4 / 111.2 | 57.6 / 33.3 |
| frozenServerBuffered | I1 x63 (27 seeds), P2 x2 (2 seeds), T1 x337 (38 seeds), T4 x250 (38 seeds) | I1 x33 (21 seeds), P2 x3 (3 seeds), T1 x105 (33 seeds), T4 x93 (33 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 262.4 / 111.2 | 57.6 / 33.3 |
| unnoticedDeparture | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| lostReleaseMessage | I1 x56 (18 seeds), P2 x520 (32 seeds), T1 x445 (34 seeds), T4 x312 (33 seeds) | I1 x5 (4 seeds), P2 x9 (6 seeds), T1 x19 (6 seeds), T4 x18 (6 seeds) | 235.6 / 59.0 | 11.3 / 0.0 | 184.4 / 44.6 | 11.0 / 0.0 |
| clockSkew | I1 x4 (3 seeds), P2 x188 (9 seeds), T1 x128 (9 seeds), T4 x71 (9 seeds) | I1 x6 (3 seeds), P2 x27 (6 seeds), T1 x25 (8 seeds), T4 x20 (8 seeds) | 257.7 / 0.0 | 58.4 / 0.0 | 269.8 / 0.0 | 48.9 / 0.0 |
| stolenReleasedThenOldWrites | I1 x6 (2 seeds), P2 x313 (40 seeds), T1 x331 (40 seeds), T4 x228 (39 seeds) | P2 x2 (1 seeds), T1 x4 (1 seeds), T4 x2 (1 seeds) | 70.0 / 47.1 | 3.3 / 0.0 | 92.9 / 43.4 | 11.5 / 0.0 |
| massDepartures | I1 x176 (30 seeds), P2 x388 (30 seeds), T1 x374 (31 seeds), T4 x216 (31 seeds) | I1 x20 (8 seeds), P2 x10 (6 seeds), T1 x34 (7 seeds), T4 x15 (7 seeds) | 211.9 / 30.2 | 13.8 / 0.0 | 174.3 / 34.6 | 12.4 / 0.0 |
| repeatedSaveFailures | I1 x83 (20 seeds), T1 x426 (20 seeds), T4 x390 (20 seeds) | I1 x63 (19 seeds), T1 x192 (23 seeds), T4 x206 (23 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 730.7 / 74.1 | 419.3 / 93.9 |
| serverLosesDataStore | I1 x26 (14 seeds), T1 x433 (40 seeds), T4 x142 (35 seeds) | I1 x19 (12 seeds), T1 x294 (40 seeds), T4 x31 (22 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 397.0 / 194.7 | 238.9 / 143.8 |
| dataStoreOutage5Min | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| dataStoreOutage1Hour | I1 x12 (4 seeds), T1 x415 (10 seeds), T4 x34 (8 seeds) | I1 x3 (1 seeds), T1 x309 (8 seeds), T4 x13 (6 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 1515.5 / 0.0 | 1620.3 / 0.0 |
| shutdownFiftyPlayers | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| giftThenCrash | I1 x11 (6 seeds), T1 x322 (39 seeds), T4 x139 (33 seeds) | I1 x14 (10 seeds), T1 x171 (37 seeds), T4 x39 (23 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 246.1 / 87.5 | 58.3 / 26.7 |
| receiptReplay | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| receiptGrantImpossible | I1 x6 (5 seeds), T1 x115 (20 seeds), T4 x228 (39 seeds) | I1 x8 (8 seeds), T1 x62 (31 seeds), T4 x92 (31 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 324.1 / 188.1 | 213.0 / 140.2 |
| transactionInterleaved | not applicable | not applicable | | | | |
| soup | I1 x235 (31 seeds), T1 x362 (35 seeds), T4 x578 (37 seeds) | I1 x86 (27 seeds), T1 x119 (29 seeds), T4 x247 (37 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 269.0 / 127.7 | 153.4 / 40.9 |

| Scenario | Seeds with a stale window, 300 s | 60 s | Coins duplicated / destroyed, 300 s | 60 s | Items lost, 300 s | 60 s | Slowest load (s), 300 s | 60 s |
|---|---|---|---|---|---|---|---|---|
| changeOfServer | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 5.5 | 5.3 |
| rapidRejoinSameServer | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0.4 | 0.5 |
| rejoinOldPlayerReferenced | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 5.3 | 5.3 |
| releaseWrittenButErrored | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 5.4 | 5.3 |
| serverCrash | 0 | 0 | 12381 / 4824 | 4158 / 1769 | 779 | 310 | 46.6 | 46.6 |
| frozenServer | 38 | 39 | 9496 / 4902 | 3185 / 1331 | 378 | 165 | 46.7 | 46.6 |
| frozenServerBuffered | 0 | 0 | 9370 / 4804 | 3064 / 1217 | 365 | 156 | 46.7 | 46.6 |
| unnoticedDeparture | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 5.5 | 5.6 |
| lostReleaseMessage | 34 | 6 | 11873 / 6415 | 520 / 142 | 364 | 24 | 46.5 | 46.5 |
| clockSkew | 9 | 8 | 3067 / 1973 | 706 / 449 | 82 | 26 | 5.5 | 5.6 |
| stolenReleasedThenOldWrites | 40 | 1 | 8611 / 5381 | 79 / 113 | 199 | 1 | 46.6 | 46.5 |
| massDepartures | 31 | 8 | 8765 / 5259 | 822 / 485 | 403 | 41 | 46.6 | 46.6 |
| repeatedSaveFailures | 0 | 0 | 12870 / 13080 | 6275 / 10998 | 997 | 818 | 46.6 | 46.6 |
| serverLosesDataStore | 0 | 0 | 9101 / 44491 | 5004 / 42860 | 2267 | 2143 | 46.4 | 46.6 |
| dataStoreOutage5Min | 0 | 0 | 0 / 28240 | 0 / 28612 | 1368 | 1359 | 318.0 | 312.8 |
| dataStoreOutage1Hour | 0 | 0 | 6858 / 342801 | 4988 / 344236 | 16476 | 16643 | 3607.5 | 3587.8 |
| shutdownFiftyPlayers | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0.3 | 0.3 |
| giftThenCrash | 0 | 0 | 7005 / 3232 | 3187 / 1008 | 147 | 72 | 46.6 | 46.5 |
| receiptReplay | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 51.0 | 15.9 |
| receiptGrantImpossible | 0 | 0 | 4923 / 1683 | 2308 / 998 | 631 | 526 | 46.7 | 46.7 |
| soup | 0 | 0 | 14713 / 15945 | 5731 / 11601 | 1450 | 911 | 190.6 | 187.1 |

Coins destroyed and items lost include what the test game itself loses when a chest write fails
during an outage: it debits the profile first and cannot tell whether the write landed. That part
does not depend on the library, which is why the outage rows barely move between the two columns.

Other measures, the same in both configurations unless said:

| Measure | Result |
|---|---|
| Failed loads | 0 in every scenario. A load never gives up while the player is there: it waited 318 s through the five-minute outage and 3607 s through the one-hour outage |
| Players sent away outside a shutdown | 0 |
| Slowest takeover of a record whose holder is gone | 46.7 s (a request, then reads at 5, 15, 25, 35 and 45 s) |
| Slowest shutdown with 50 players and calls of 1 to 3 s | 4.1 s (300 s), 5.3 s (60 s); none killed at 30 s; no release left in flight; nothing lost |
| Writes that landed while the call raised | 120 in `releaseWrittenButErrored`, 150 (300 s) and 349 (60 s) in `repeatedSaveFailures`, 349 and 562 in `receiptReplay`. None led to a breach |
| Recognised later as its own write | not applicable: the record keeps no `lastSession`, so the library can only report `Failed` and write again |
| Releases that landed but were not reported saved | all of them (for instance 591 of 591 in `changeOfServer`), see below |
| Thread errors in the library or the game | 0 |
| `transactionInterleaved` | not applicable: the library has no transaction across keys |

## What it means for ProfileStore with Scribe's patches

**Sound, in every run:**

- **P1.** No write by a server that did not hold the record, in 1680 runs. The session counter
  never went down. After a record was taken and then released by the taker, the old holder's save
  found no lock and wrote nothing (`stolenReleasedThenOldWrites`): an absent lock is not taken for
  one's own.
- **E1.** Every save reported `Saved` was on the key with exactly that data, including under writes
  that landed while the call raised.
- **E2, T5.** No receipt was granted twice, and none was answered `PurchaseGranted` without being
  in the stored profile, with half the platform's answers lost, with writes raising after landing,
  and on a server whose saves could not land (`receiptGrantImpossible`: always `NotProcessedYet`).
  This relies on `SaveAwait`, which is Scribe's addition.
- **E4.** Shutdown with fifty players and a slow data store finished in about five seconds, waited
  for the releases already in flight, and lost nothing.
- **E5.** No load ever wrote over data it had failed to read.
- **P4, clean cases.** Changing server, rejoining the same server within two seconds, rejoining
  while the previous Player object was still being handled, and a release whose write landed but
  raised: no loss, no breach, in both configurations. The control `unnoticedDeparture` is clean
  too: when messaging works, the old holder releases before the new one takes.

**The holes, by requirement:**

- **P2, the stale holder.** When the release message is lost, the old server only learns from its
  next save of that profile. With 300 s it went on serving for up to 236 s (median 59 s), in 34
  seeds of 40, and let 520 value movements through in 32 of them; `massDepartures` shows 212 s. With 60 s the
  window drops to 11 s and 6 seeds, for a reason worth keeping: the request to release is also
  written in the key (`ForceLoadSession`), so a holder that saves within the 45 s the taker waits
  releases by itself. The window is not closed, it is as long as the save interval.
- **P2, the frozen server.** A server frozen long enough loses its records to the 45 s takeover.
  When it resumes it served the stale profile for up to 2.5 s (300 s) or 0.3 s (60 s) before a
  save or the handling of the departure ended the session, and in 24 seeds of 40 (19 with 60 s) a
  gift, a drop or a deposit went through in that time. If MessagingService delivers on resume
  (`frozenServerBuffered`), the window is too short to measure but 2 or 3 seeds still leak, because
  the threads resume in any order. Nothing in the library stops value leaving between the takeover
  and the moment the old server hears of it.
- **P3, taking from a live holder.** The takeover at 45 s does not depend on any sign of life: in
  `serverLosesDataStore` a live server that merely cannot write loses its players' records, with
  up to 397 s of their progress (239 s with 60 s). And `ASSUME_DEAD` compares the wall clocks of
  two servers: with clocks off by several minutes (`clockSkew`), 9 seeds of 40 saw a live holder's
  record taken at once and without a message, leaving it stale for up to 258 s (58 s with 60 s).
  Clocks that far apart are not expected on Roblox servers; the scenario shows what the rule does
  if they are.
- **P5, the long outage.** Five minutes of outage lost nothing and sent nobody away. After an hour,
  up to 10 seeds of 40 ended with half-durable transfers and the worst lost 1516 s of play (1620 s with 60 s): once nothing has been written
  for 630 s the record counts as dead, so when the data stores come back the new server's load can
  land before the old server's pending release, take the record without waiting, and start from
  the last save before the outage. A shorter auto-save does not help here.
- **E3, what a crash costs.** Up to 270 s of play with 300 s (median 136 s), 62 s with 60 s
  (median 44 s). With writes failing four times in five for fifteen minutes and then a crash, up to
  731 s (419 s with 60 s): a failed auto-save is not tried again before the next period.
- **E1, saying what a save did.** The answer to a release is not usable: the patched library
  reports `NotOwned` for its own successful final save (once that save has cleared the lock, the
  check it runs on the answer no longer finds the session in the key), so a release that landed and
  a session that was lost look the same. The adapter reports `Unknown`. A game that wants to know
  whether the last save landed has to call `SaveAwait` before `EndSession`.
- **T1, T4, I1, transfers.** In every scenario where a session is lost with unsaved progress, value
  moved by hand between two keys ends up half durable. `giftThenCrash` alone duplicates a gift in
  39 seeds of 40 (37 with 60 s). A shorter auto-save divides the counts by about three and does
  not remove them. This is requirement T1 to T4 territory: it needs transfers the library knows
  about, which ProfileStore does not have.

**The 60 s setting, in one line:** it shrinks every window that is bounded by the save interval
(crash loss 270 s to 62 s, stale holder 236 s to 11 s) at the price of five times as many auto-saves, and changes
nothing that is not (takeover of a live holder that cannot write, the long outage, transfers).

## Checks on the numbers

- The stale window with a lost message has a theoretical bound of 255 s with 300 s (the save
  period minus the 45 s takeover): measured 236 s. KeepBlox's own bench measured 244.5 s on
  unpatched ProfileStore 1.0.3 for the same story.
- The takeover of a dead holder is five waits after the request (5, 10, 10, 10, 10 s) plus calls:
  measured 46.7 s, which is also what KeepBlox's bench reports (46.6 s).
- Crash loss is bounded by the save period plus one action: measured 270 s and 62 s.
- One number looked wrong and was traced: a 51 s load in `receiptReplay`, seed 23. Six writes of
  that load in a row landed and raised, each followed by the library's growing back-off. With a one
  in five chance per write this is rare but it is not a defect of the bench: the fault rate over
  that run is 38 in 192.
- The first version of the fake let a caller's later changes reach a value already sent, which
  showed as false E1 breaches. The fake now copies at the call, with a spec, and E1 is clean.

## Added since: `shutdownDuringPurchase`

The scenario was added after the tables above, so it is not in them. Run alone on the current
fake (seeds 1 to 40, both configurations): no violation, no data lost, 480 loads and none failed,
no shutdown killed at 30 s, the slowest shutdown 4.1 s (300 s) and 3.7 s (60 s). T5 and E2 hold:
every purchase cut by the shutdown was answered `NotProcessedYet` or was in the key, and its replay
on the next server granted it once. As everywhere, no release was reported saved (253 of 253 and
229 of 229).

## The naive adapter, for contrast

The same sweep on the deliberately broken module (`--adapter naive`: `GetAsync`, `SetAsync` every
30 seconds, no lock, the template when a read fails) breaches P1 in every seed of every scenario
where two servers hold a profile at once (633 times in `lostReleaseMessage`, with a stale window of
up to 816 s), E4 in every seed of the shutdown (320 releases cut), E5 in 17 seeds of the
five-minute outage, T5 in 21 seeds of each outage, and loses up to 57 s of play on a plain rejoin
of the same server. With its two-write "transaction" (`--adapter naive-transact`),
`transactionInterleaved` breaches T2 in 17 seeds of 40. The checks bite.

## Seeds to replay

Every seed in which a requirement was breached, by configuration. For example:
`lune run bench -- replay lostReleaseMessage 3 --adapter profilestore`.

#### profilestore
- `serverCrash` I1: 1 2 4 5 6 7 9 10 11 12 14 15 16 17 18 19 21 24 25 26 27 28 29 31 34 35 36 37 38 39 40
- `serverCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverCrash` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `frozenServer` I1: 2 5 7 9 13 14 15 16 17 19 21 23 24 25 27 29 31 32 33 34 35 36 38 40
- `frozenServer` P2: 1 3 4 7 8 12 15 16 17 19 20 21 22 23 24 25 26 27 30 31 34 36 39 40
- `frozenServer` T1: 1 2 3 4 5 6 7 8 9 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 38 39 40
- `frozenServer` T4: 1 2 3 4 5 6 7 8 9 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 38 39 40
- `frozenServerBuffered` I1: 2 4 5 6 7 9 13 14 15 16 17 19 21 23 24 25 27 28 29 31 32 33 34 35 36 38 40
- `frozenServerBuffered` P2: 4 11
- `frozenServerBuffered` T1: 1 2 3 4 5 6 7 8 9 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 38 39 40
- `frozenServerBuffered` T4: 1 2 3 4 5 6 7 8 9 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 38 39 40
- `lostReleaseMessage` I1: 5 8 11 14 16 17 18 19 21 23 24 31 32 33 34 35 37 39
- `lostReleaseMessage` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 16 17 18 21 22 23 24 25 27 30 31 32 33 34 35 37 39 40
- `lostReleaseMessage` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 16 17 18 19 21 22 23 24 25 26 27 30 31 32 33 34 35 37 39 40
- `lostReleaseMessage` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 16 17 19 21 22 23 24 25 26 27 30 31 32 33 34 35 37 39 40
- `clockSkew` I1: 3 6 8
- `clockSkew` P2: 3 5 6 7 8 18 22 27 30
- `clockSkew` T1: 3 5 6 7 8 18 22 27 30
- `clockSkew` T4: 3 5 6 7 8 18 22 27 30
- `stolenReleasedThenOldWrites` I1: 14 37
- `stolenReleasedThenOldWrites` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `stolenReleasedThenOldWrites` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `stolenReleasedThenOldWrites` T4: 1 2 3 4 5 6 7 8 9 10 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `massDepartures` I1: 1 2 3 4 6 8 9 10 11 15 16 17 18 19 20 21 22 24 25 26 27 29 30 32 33 34 37 38 39 40
- `massDepartures` P2: 1 2 3 4 8 9 10 11 13 15 16 17 18 19 20 21 22 24 25 26 27 29 30 32 33 34 37 38 39 40
- `massDepartures` T1: 1 2 3 4 6 8 9 10 11 13 15 16 17 18 19 20 21 22 24 25 26 27 29 30 32 33 34 37 38 39 40
- `massDepartures` T4: 1 2 3 4 6 8 9 10 11 13 15 16 17 18 19 20 21 22 24 25 26 27 29 30 32 33 34 37 38 39 40
- `repeatedSaveFailures` I1: 3 8 9 10 12 13 14 15 17 19 20 22 28 31 33 34 35 37 39 40
- `repeatedSaveFailures` T1: 3 8 9 10 12 13 14 15 17 19 20 22 28 31 33 34 35 37 39 40
- `repeatedSaveFailures` T4: 3 8 9 10 12 13 14 15 17 19 20 22 28 31 33 34 35 37 39 40
- `serverLosesDataStore` I1: 9 10 14 16 20 24 27 28 29 31 34 35 38 40
- `serverLosesDataStore` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 16 17 19 20 21 22 23 25 26 27 28 29 30 31 32 34 35 37 38 39 40
- `dataStoreOutage1Hour` I1: 9 21 36 37
- `dataStoreOutage1Hour` T1: 3 6 9 12 17 20 21 33 36 37
- `dataStoreOutage1Hour` T4: 3 6 9 12 17 21 33 37
- `giftThenCrash` I1: 10 17 29 31 34 35
- `giftThenCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `giftThenCrash` T4: 4 5 7 8 9 10 11 13 14 15 16 17 18 20 21 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `receiptGrantImpossible` I1: 4 10 15 31 37
- `receiptGrantImpossible` T1: 1 4 9 10 12 14 15 16 17 19 20 24 28 32 34 35 36 37 39 40
- `receiptGrantImpossible` T4: 1 2 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `soup` I1: 2 3 6 7 9 10 12 14 15 17 18 19 20 21 22 23 24 25 27 28 29 30 31 32 34 35 36 37 38 39 40
- `soup` T1: 2 3 4 6 7 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 27 28 29 30 31 32 34 35 36 37 38 39 40
- `soup` T4: 2 3 4 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 34 35 36 37 38 39 40
#### profilestore-60
- `serverCrash` I1: 1 2 4 8 9 11 14 15 16 17 18 19 21 25 26 27 31 36 38 40
- `serverCrash` T1: 1 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 29 30 31 32 33 34 35 36 37 38 39 40
- `serverCrash` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 37 38 39 40
- `frozenServer` I1: 1 2 7 8 11 12 13 14 16 17 19 23 24 25 26 27 28 29 31 35 37 40
- `frozenServer` P2: 3 8 10 13 14 15 17 19 23 26 28 29 30 33 34 35 38 39 40
- `frozenServer` T1: 1 2 3 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 22 23 24 26 28 29 30 31 33 34 35 37 38 39 40
- `frozenServer` T4: 2 3 5 6 8 9 10 11 12 13 14 15 16 17 19 20 22 23 24 25 26 27 28 29 31 32 33 34 36 37 38 39 40
- `frozenServerBuffered` I1: 1 2 7 8 11 12 13 14 16 19 20 23 24 25 27 28 29 31 35 37 40
- `frozenServerBuffered` P2: 29 33 38
- `frozenServerBuffered` T1: 1 2 3 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 22 23 24 26 28 29 30 31 33 34 35 37 38 39 40
- `frozenServerBuffered` T4: 2 3 5 6 8 9 10 11 12 13 14 15 16 17 19 20 22 23 24 25 26 27 28 29 31 32 33 34 36 37 38 39 40
- `lostReleaseMessage` I1: 9 18 36 37
- `lostReleaseMessage` P2: 9 14 18 33 36 37
- `lostReleaseMessage` T1: 9 14 18 33 36 37
- `lostReleaseMessage` T4: 9 14 18 33 36 37
- `clockSkew` I1: 4 7 8
- `clockSkew` P2: 3 4 6 8 18 27
- `clockSkew` T1: 3 4 6 7 8 18 22 27
- `clockSkew` T4: 3 4 6 7 8 18 22 27
- `stolenReleasedThenOldWrites` P2: 36
- `stolenReleasedThenOldWrites` T1: 36
- `stolenReleasedThenOldWrites` T4: 36
- `massDepartures` I1: 1 2 12 15 16 24 26 35
- `massDepartures` P2: 2 15 16 24 26 35
- `massDepartures` T1: 2 12 15 16 24 26 35
- `massDepartures` T4: 1 2 12 15 24 26 35
- `repeatedSaveFailures` I1: 1 3 4 5 8 9 10 15 17 19 20 21 25 27 29 32 35 37 40
- `repeatedSaveFailures` T1: 1 3 4 5 8 9 10 12 15 17 19 20 21 23 25 27 29 31 32 33 35 37 40
- `repeatedSaveFailures` T4: 1 3 4 5 8 9 10 12 15 17 19 20 21 23 25 27 29 31 32 33 35 37 40
- `serverLosesDataStore` I1: 14 16 19 21 24 27 28 30 34 37 38 39
- `serverLosesDataStore` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` T4: 2 3 4 5 12 13 14 15 17 18 19 22 28 29 30 31 32 33 35 37 38 39
- `dataStoreOutage1Hour` I1: 21
- `dataStoreOutage1Hour` T1: 3 6 8 13 17 20 21 22
- `dataStoreOutage1Hour` T4: 3 6 13 17 20 21
- `giftThenCrash` I1: 9 14 26 27 31 32 34 35 36 37
- `giftThenCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 14 15 16 17 18 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 40
- `giftThenCrash` T4: 5 6 7 8 11 12 14 16 17 18 20 21 23 24 26 27 29 31 32 33 34 36 38
- `receiptGrantImpossible` I1: 9 14 18 19 22 30 34 35
- `receiptGrantImpossible` T1: 1 2 3 4 5 6 7 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 27 29 30 31 35 36 37 40
- `receiptGrantImpossible` T4: 1 2 4 5 6 7 8 9 13 14 15 16 18 19 20 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39
- `soup` I1: 1 3 4 6 9 10 11 12 13 14 15 16 18 20 22 25 26 27 28 29 30 34 35 37 38 39 40
- `soup` T1: 3 4 5 7 9 10 12 13 14 15 16 19 20 22 24 25 26 27 28 29 30 31 32 33 34 35 37 38 40
- `soup` T4: 1 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 22 23 24 25 26 27 28 29 30 31 32 33 34 35 37 38 39 40
