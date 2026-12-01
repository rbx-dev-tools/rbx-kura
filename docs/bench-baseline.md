# Baseline: ProfileStore in the bench

The bench (`docs/bench.md`) run against the library most Roblox games use: ProfileStore 1.0.3 as
patched by Scribe (`bench/reference/profilestore`, see `THIRD-PARTY.md`). These are the numbers
our own library has to beat, on the scenarios it will be held to.

- **Bench commit**: `427427a`. **Seeds**: 1 to 40 of each scenario. **Runtime**: Lune 0.10.4.
- **The read cache of the servers is on**, as measured on the real service: a value a server read
  or wrote is served to it again for 0 to 4 seconds, to `GetAsync` and to the first run of an
  `UpdateAsync` transform. The same sweeps were run with the cache off, to say what it changes:
  see [What the read cache changed](#what-the-read-cache-changed).
- **Two configurations**, side by side: the library's own `AUTO_SAVE_PERIOD` of 300 seconds
  (adapter `profilestore`), and 60 seconds (adapter `profilestore-60`,
  `ProfileStore.SetConstant("AUTO_SAVE_PERIOD", 60)`, everything else unchanged), a setting games
  commonly use.
- 50 scenarios, of which 38 run on ProfileStore: the other 12 need a module it does not have
  (transfers, transactions, refunds, switches, an audit, naming) and are listed as not applicable.
  2 x 1520 runs, about 800 hours of simulated time, in under thirteen minutes.
- To reproduce: `lune run bench -- sweep --seeds 40 --adapter profilestore` (or `profilestore-60`,
  and `--cache off` for the comparison); one run:
  `lune run bench -- replay <scenario> <seed> --adapter <adapter>`.

This is a simulation. Every number below is what the model of `docs/bench.md` gives, with its
limits; none has been checked on real servers yet.

## How to read the tables

- **Violations** are counted over the forty seeds, by requirement id, with the number of seeds in
  which each id was breached at least once. [Violations by rule](#violations-by-rule) splits each
  id into the rules behind it.
- **P1, E1, E2, E4, E5, P4, T5, I4, S1, S3, N1, X5 never appear**: ProfileStore breached none of
  them in any run.
- **T1, T4 and I1 come from the test game, moving value between two keys by hand.** ProfileStore
  offers nothing for a transfer between two profiles or between a profile and another key, so the
  game does what a normal game does: it changes both profiles in memory (a gift, a trade), or
  debits the profile in memory and writes the other key (a deposit, a dropped item picked up by
  someone else). Each profile is then saved on its own schedule. Whenever one side is saved and
  the other is lost (a crash, a session taken over with the progress since its last save), the
  transfer is half durable: coins or an item exist twice, or are gone. ProfileStore's own writes
  are correct in every one of these runs; what the counts measure is how much a game that moves
  value is exposed during the library's loss windows.
- **P2 has two rules.** "Value left through a server that no longer holds the record" counts the
  gifts, trades, drops and deposits a server let through after it had stopped being the holder.
  "Value left a record whose last save had not succeeded" counts those it let through after the
  library reported a save of that session as `Failed` or `NotOwned`, until the next `Saved`: the
  rule of when value can move that requirement P2 asks for and that ProfileStore does not have. The second
  rule is new in the bench and accounts for nearly all of the P2 counts (147,569 of 149,834 with
  300 s). The bench assumes the worst in both: as long as a server believes a player present, the
  game keeps acting on the profile.
- **P3** counts the records whose lock passed to another server while the holder was running and
  its game still served that profile.
- **S2 and E6 come from the test game too**: it migrates in place, as a game on ProfileStore has
  to, and it puts no limit on deposits.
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
| gameUpdate | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| serverCrash | I1 x94 (27 seeds), T1 x398 (39 seeds), T4 x537 (40 seeds) | I1 x54 (29 seeds), T1 x121 (38 seeds), T4 x163 (38 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 266.5 / 142.5 | 64.8 / 40.8 |
| frozenServer | I1 x72 (24 seeds), P2 x33 (26 seeds), P3 x1 (1 seeds), T1 x449 (40 seeds), T4 x274 (40 seeds) | I1 x45 (23 seeds), P2 x19 (18 seeds), T1 x112 (36 seeds), T4 x87 (29 seeds) | 2.5 / 0.3 | 0.3 / 0.2 | 265.3 / 124.6 | 54.5 / 29.6 |
| frozenServerBuffered | I1 x72 (24 seeds), P2 x5 (5 seeds), T1 x441 (40 seeds), T4 x269 (40 seeds) | I1 x44 (27 seeds), P2 x5 (5 seeds), T1 x107 (36 seeds), T4 x82 (30 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 265.3 / 124.6 | 54.5 / 29.6 |
| unnoticedDeparture | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| lostReleaseMessage | I1 x76 (21 seeds), P2 x618 (34 seeds), P3 x35 (35 seeds), T1 x569 (35 seeds), T4 x285 (35 seeds) | I1 x3 (1 seeds), P2 x12 (6 seeds), P3 x6 (6 seeds), T1 x22 (6 seeds), T4 x13 (6 seeds) | 197.1 / 87.5 | 11.6 / 0.0 | 180.3 / 39.7 | 12.0 / 0.0 |
| clockSkew | I1 x12 (4 seeds), P2 x243 (11 seeds), P3 x11 (11 seeds), T1 x201 (11 seeds), T4 x94 (11 seeds) | I1 x8 (5 seeds), P2 x34 (8 seeds), P3 x9 (9 seeds), T1 x36 (9 seeds), T4 x14 (6 seeds) | 181.3 / 0.0 | 29.5 / 0.0 | 215.5 / 0.0 | 48.6 / 0.0 |
| renewalFailing | I1 x28 (15 seeds), P2 x6206 (40 seeds), T1 x390 (40 seeds), T4 x124 (35 seeds) | I1 x32 (22 seeds), P2 x6470 (40 seeds), T1 x226 (40 seeds), T4 x30 (19 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 329.4 / 127.7 | 155.4 / 82.3 |
| stolenReleasedThenOldWrites | I1 x4 (4 seeds), P2 x350 (40 seeds), P3 x40 (40 seeds), T1 x457 (40 seeds), T4 x225 (40 seeds) | P3 x1 (1 seeds), T1 x11 (1 seeds), T4 x3 (1 seeds) | 69.9 / 47.5 | 1.5 / 0.0 | 93.9 / 42.2 | 12.5 / 0.0 |
| massDepartures | I1 x206 (31 seeds), P2 x416 (31 seeds), P3 x31 (31 seeds), T1 x426 (31 seeds), T4 x259 (31 seeds) | I1 x22 (6 seeds), P2 x11 (4 seeds), P3 x7 (7 seeds), T1 x33 (7 seeds), T4 x18 (7 seeds) | 204.5 / 48.2 | 13.8 / 0.0 | 232.3 / 35.3 | 20.9 / 0.0 |
| repeatedSaveFailures | I1 x78 (20 seeds), P2 x9073 (40 seeds), T1 x679 (22 seeds), T4 x500 (22 seeds) | I1 x61 (19 seeds), P2 x8787 (40 seeds), T1 x207 (26 seeds), T4 x171 (25 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 1079.3 / 236.4 | 428.6 / 82.0 |
| failedSaveThenTransfer | P2 x2805 (40 seeds) | P2 x2391 (40 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| serverLosesDataStore | I1 x23 (11 seeds), P2 x11597 (40 seeds), T1 x580 (40 seeds), T4 x146 (36 seeds) | I1 x23 (17 seeds), P2 x11618 (40 seeds), T1 x355 (40 seeds), T4 x49 (27 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 318.6 / 183.4 | 240.6 / 123.7 |
| dataStoreOutage5Min | P2 x7995 (40 seeds) | P2 x8333 (40 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| dataStoreOutage1Hour | I1 x6 (4 seeds), P2 x100194 (40 seeds), T1 x603 (9 seeds), T4 x22 (7 seeds) | I1 x4 (4 seeds), P2 x101699 (40 seeds), T1 x702 (10 seeds), T4 x9 (7 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 1557.9 / 0.0 | 1666.3 / 0.0 |
| failedRead | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| shutdownFiftyPlayers | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| ordinaryActionSpam | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| tradeSpam | E6 x40 (40 seeds), P2 x243 (3 seeds) | E6 x40 (40 seeds), P2 x2953 (23 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| unboundedList | E7 x380 (40 seeds), I1 x54 (18 seeds), P2 x2436 (40 seeds), T1 x1652 (40 seeds), T4 x792 (40 seeds) | E7 x618 (40 seeds), I1 x81 (30 seeds), P2 x2978 (40 seeds), T1 x1441 (40 seeds), T4 x758 (40 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 609.0 / 485.2 | 480.6 / 450.9 |
| refusedString | E7 x383 (40 seeds), I1 x23 (8 seeds), P2 x2283 (40 seeds), T1 x1545 (40 seeds), T4 x748 (40 seeds) | E7 x605 (40 seeds), I1 x60 (22 seeds), P2 x2779 (40 seeds), T1 x1385 (40 seeds), T4 x695 (40 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 572.3 / 463.4 | 456.4 / 422.6 |
| giftThenCrash | I1 x6 (5 seeds), T1 x370 (40 seeds), T4 x123 (34 seeds) | I1 x4 (4 seeds), T1 x191 (37 seeds), T4 x30 (20 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 217.2 / 81.7 | 64.0 / 28.3 |
| replayedDelivery | not applicable: the library has no transfers | | | | | |
| lateRedelivery | not applicable: the library has no transfers | | | | | |
| floodedInbox | not applicable: the library has no transfers | | | | | |
| receiptReplay | P2 x1702 (40 seeds) | P2 x2024 (40 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| receiptGrantImpossible | I1 x8 (6 seeds), P2 x770 (40 seeds), T1 x143 (22 seeds), T4 x215 (39 seeds) | I1 x6 (6 seeds), P2 x1073 (40 seeds), T1 x76 (35 seeds), T4 x73 (32 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 296.9 / 185.2 | 203.6 / 131.9 |
| shutdownDuringPurchase | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| refund | not applicable: the library has no refunds | | | | | |
| transactionInterleaved | not applicable: the library has no transactions | | | | | |
| sameItemTwoTrades | not applicable: the library has no transactions | | | | | |
| orphanTransaction | not applicable: the library has no transactions | | | | | |
| switchOffDuringTrade | not applicable: the library has no switches | | | | | |
| conservationAudit | not applicable: the library has no audit | | | | | |
| valueCreatingBug | not applicable: the library has no audit | | | | | |
| corruptSlice | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| validateBrokenForAll | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| unknownSliceKept | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| failingMigration | S2 x80 (40 seeds) | S2 x80 (40 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| rollbackAfterPartialMigration | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| placesPublishedApart | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| erasureWhileConnected | P2 x600 (40 seeds) | P2 x219 (36 seeds) | 178.7 / 78.1 | 58.8 / 24.4 | 0.0 / 0.0 | 0.0 / 0.0 |
| scopedIdPlayer | none | none | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 | 0.0 / 0.0 |
| isolatedTester | not applicable: the library has no naming | | | | | |
| nameVersionChanged | not applicable: the library has no naming | | | | | |
| soup | I1 x262 (36 seeds), P2 x2265 (35 seeds), T1 x443 (34 seeds), T4 x597 (39 seeds) | I1 x98 (28 seeds), P2 x4034 (39 seeds), T1 x186 (35 seeds), T4 x264 (36 seeds) | 0.0 / 0.0 | 0.0 / 0.0 | 292.1 / 136.8 | 136.6 / 44.7 |

| Scenario | Seeds with a stale window, 300 s | 60 s | Coins duplicated / destroyed, 300 s | 60 s | Items lost, 300 s | 60 s | Failed loads, 300 s | 60 s | Slowest load (s), 300 s | 60 s |
|---|---|---|---|---|---|---|---|---|---|---|
| changeOfServer | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 720 | 0 of 720 | 5.4 | 5.5 |
| rapidRejoinSameServer | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 320 | 0 of 320 | 0.4 | 0.4 |
| rejoinOldPlayerReferenced | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 280 | 0 of 280 | 5.2 | 5.2 |
| releaseWrittenButErrored | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 240 | 0 of 240 | 0.4 | 5.4 |
| gameUpdate | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 632 | 0 of 646 | 5.5 | 5.2 |
| serverCrash | 0 | 0 | 14410 / 6046 | 4378 / 2159 | 808 | 338 | 0 of 320 | 0 of 320 | 46.6 | 46.6 |
| frozenServer | 40 | 38 | 10909 / 6810 | 3089 / 1519 | 382 | 159 | 0 of 240 | 0 of 240 | 46.6 | 46.5 |
| frozenServerBuffered | 0 | 0 | 10648 / 6682 | 2947 / 1381 | 371 | 146 | 0 of 240 | 0 of 240 | 46.6 | 46.5 |
| unnoticedDeparture | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 200 | 0 of 200 | 5.6 | 5.6 |
| lostReleaseMessage | 35 | 6 | 13409 / 9797 | 579 / 525 | 421 | 33 | 0 of 200 | 0 of 200 | 46.6 | 46.6 |
| clockSkew | 11 | 9 | 4461 / 2895 | 775 / 656 | 98 | 41 | 0 of 200 | 0 of 200 | 5.6 | 5.6 |
| renewalFailing | 0 | 0 | 7850 / 25636 | 4002 / 24495 | 1173 | 1114 | 0 of 200 | 0 of 200 | 46.5 | 46.5 |
| stolenReleasedThenOldWrites | 40 | 1 | 10269 / 6631 | 242 / 78 | 233 | 4 | 0 of 200 | 0 of 200 | 46.6 | 46.5 |
| massDepartures | 31 | 7 | 10321 / 7053 | 789 / 359 | 482 | 42 | 0 of 2280 | 0 of 2280 | 46.6 | 46.4 |
| repeatedSaveFailures | 0 | 0 | 18472 / 16348 | 5594 / 10958 | 1173 | 678 | 0 of 263 | 0 of 272 | 46.5 | 46.6 |
| failedSaveThenTransfer | 0 | 0 | 0 / 8434 | 0 / 8387 | 201 | 196 | 0 of 120 | 0 of 120 | 0.3 | 0.3 |
| serverLosesDataStore | 0 | 0 | 11107 / 46514 | 6555 / 41594 | 2236 | 2056 | 0 of 200 | 0 of 200 | 46.6 | 46.6 |
| dataStoreOutage5Min | 0 | 0 | 0 / 26967 | 0 / 27427 | 1316 | 1289 | 0 of 320 | 0 of 320 | 293.0 | 298.6 |
| dataStoreOutage1Hour | 0 | 0 | 9336 / 333479 | 11110 / 337693 | 16107 | 16287 | 0 of 320 | 0 of 320 | 3527.0 | 3527.0 |
| failedRead | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 160 | 0 of 160 | 92.1 | 92.0 |
| shutdownFiftyPlayers | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 2000 | 0 of 2000 | 0.3 | 0.3 |
| ordinaryActionSpam | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 120 | 0 of 120 | 0.3 | 0.3 |
| tradeSpam | 0 | 0 | 0 / 17410 | 0 / 17659 | 16 | 24 | 0 of 160 | 0 of 160 | 0.3 | 0.3 |
| unboundedList | 0 | 0 | 37484 / 25653 | 34444 / 23336 | 875 | 765 | 0 of 120 | 0 of 120 | 46.6 | 46.6 |
| refusedString | 0 | 0 | 35174 / 22909 | 32242 / 21241 | 715 | 623 | 0 of 120 | 0 of 120 | 46.5 | 46.6 |
| giftThenCrash | 0 | 0 | 7148 / 3438 | 3361 / 1090 | 133 | 65 | 0 of 160 | 0 of 160 | 46.7 | 46.6 |
| receiptReplay | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 334 | 0 of 337 | 8.1 | 15.8 |
| receiptGrantImpossible | 0 | 0 | 5157 / 2059 | 2162 / 1090 | 604 | 493 | 0 of 160 | 0 of 160 | 46.7 | 46.7 |
| shutdownDuringPurchase | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 368 | 0 of 378 | 4.5 | 8.9 |
| corruptSlice | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 80 of 200 | 80 of 200 | 0.3 | 0.3 |
| validateBrokenForAll | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 240 of 720 | 240 of 720 | 0.3 | 0.3 |
| unknownSliceKept | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 200 | 0 of 200 | 0.3 | 5.2 |
| failingMigration | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 160 of 320 | 160 of 320 | 0.3 | 0.3 |
| rollbackAfterPartialMigration | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 40 of 520 | 40 of 520 | 5.4 | 0.3 |
| placesPublishedApart | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 148 of 640 | 151 of 640 | 5.1 | 5.3 |
| erasureWhileConnected | 40 | 40 | 0 / 0 | 0 / 0 | 109 | 100 | 0 of 160 | 0 of 160 | 0.3 | 0.3 |
| scopedIdPlayer | 0 | 0 | 0 / 0 | 0 / 0 | 0 | 0 | 0 of 400 | 0 of 400 | 5.3 | 5.3 |
| soup | 0 | 0 | 16253 / 16580 | 6919 / 11622 | 1380 | 1019 | 4 of 2779 | 3 of 2763 | 130.1 | 194.7 |

| Scenario | Slowest shutdown (s), 300 s | 60 s | Writes landed but errored, 300 s | 60 s | Releases landed but not reported saved, 300 s | 60 s | Kicks, 300 s | 60 s | Thread errors |
|---|---|---|---|---|---|---|---|---|---|
| changeOfServer | 0.3 | 0.3 | 0 | 0 | 610 of 610 | 600 of 600 | 0 | 0 | 0 / 0 |
| rapidRejoinSameServer | 0.3 | 0.3 | 0 | 0 | 252 of 252 | 244 of 244 | 0 | 0 | 0 / 0 |
| rejoinOldPlayerReferenced | 0.3 | 0.3 | 0 | 0 | 220 of 220 | 214 of 214 | 0 | 0 | 0 / 0 |
| releaseWrittenButErrored | 0.3 | 0.3 | 120 | 120 | 193 of 193 | 178 of 178 | 0 | 0 | 0 / 0 |
| gameUpdate | 0.4 | 0.4 | 0 | 0 | 305 of 305 | 337 of 337 | 0 | 0 | 0 / 0 |
| serverCrash | 0.3 | 0.3 | 0 | 0 | 86 of 86 | 82 of 82 | 0 | 0 | 0 / 0 |
| frozenServer | 0.3 | 0.3 | 0 | 0 | 138 of 138 | 124 of 124 | 0 | 0 | 0 / 0 |
| frozenServerBuffered | 0.3 | 0.3 | 0 | 0 | 116 of 116 | 126 of 126 | 0 | 0 | 0 / 0 |
| unnoticedDeparture | 0.3 | 0.3 | 0 | 0 | 79 of 79 | 81 of 81 | 0 | 0 | 0 / 0 |
| lostReleaseMessage | 0.3 | 0.3 | 0 | 0 | 84 of 84 | 79 of 79 | 0 | 0 | 0 / 0 |
| clockSkew | 0.3 | 0.3 | 0 | 0 | 79 of 79 | 86 of 86 | 0 | 0 | 0 / 0 |
| renewalFailing | 0.3 | 0.3 | 0 | 0 | 75 of 75 | 75 of 75 | 0 | 0 | 0 / 0 |
| stolenReleasedThenOldWrites | 0.3 | 0.3 | 0 | 0 | 126 of 126 | 101 of 101 | 0 | 0 | 0 / 0 |
| massDepartures | 0.3 | 0.4 | 0 | 0 | 1736 of 1736 | 1548 of 1548 | 0 | 0 | 0 / 0 |
| repeatedSaveFailures | 0.3 | 0.3 | 143 | 350 | 125 of 125 | 112 of 112 | 0 | 0 | 0 / 0 |
| failedSaveThenTransfer | 0.3 | 0.3 | 0 | 0 | 58 of 58 | 63 of 63 | 0 | 0 | 0 / 0 |
| serverLosesDataStore | 0.3 | 0.3 | 0 | 0 | 127 of 127 | 130 of 130 | 0 | 0 | 0 / 0 |
| dataStoreOutage5Min | 0.3 | 0.3 | 0 | 0 | 198 of 198 | 189 of 189 | 0 | 0 | 0 / 0 |
| dataStoreOutage1Hour | 0.3 | 0.3 | 0 | 0 | 199 of 199 | 194 of 194 | 0 | 0 | 0 / 0 |
| failedRead | 0.3 | 0.3 | 0 | 0 | 97 of 97 | 97 of 97 | 0 | 0 | 0 / 0 |
| shutdownFiftyPlayers | 3.7 | 3.8 | 0 | 0 | 1157 of 1157 | 1223 of 1223 | 0 | 0 | 0 / 0 |
| ordinaryActionSpam | 0.3 | 0.3 | 0 | 0 | 61 of 61 | 55 of 55 | 0 | 0 | 0 / 0 |
| tradeSpam | 0.3 | 0.3 | 0 | 0 | 97 of 97 | 78 of 78 | 0 | 0 | 0 / 0 |
| unboundedList | 0.3 | 0.3 | 0 | 0 | 80 of 80 | 85 of 85 | 0 | 0 | 0 / 0 |
| refusedString | 0.3 | 0.3 | 0 | 0 | 84 of 84 | 86 of 86 | 0 | 0 | 0 / 0 |
| giftThenCrash | 0.3 | 0.3 | 0 | 0 | 82 of 82 | 85 of 85 | 0 | 0 | 0 / 0 |
| receiptReplay | 7.7 | 3.6 | 336 | 536 | 239 of 239 | 264 of 264 | 0 | 0 | 0 / 0 |
| receiptGrantImpossible | 0.3 | 0.3 | 0 | 0 | 38 of 38 | 40 of 40 | 0 | 0 | 0 / 0 |
| shutdownDuringPurchase | 4.0 | 4.4 | 0 | 0 | 177 of 177 | 176 of 176 | 0 | 0 | 0 / 0 |
| corruptSlice | 0.3 | 0.3 | 0 | 0 | 161 of 161 | 166 of 166 | 80 | 80 | 0 / 0 |
| validateBrokenForAll | 0.3 | 0.3 | 0 | 0 | 600 of 600 | 626 of 626 | 240 | 240 | 0 / 0 |
| unknownSliceKept | 0.3 | 0.3 | 0 | 0 | 153 of 153 | 147 of 147 | 0 | 0 | 0 / 0 |
| failingMigration | 0.3 | 0.4 | 0 | 0 | 277 of 277 | 278 of 278 | 160 | 160 | 0 / 0 |
| rollbackAfterPartialMigration | 0.3 | 0.3 | 0 | 0 | 323 of 323 | 324 of 324 | 40 | 40 | 0 / 0 |
| placesPublishedApart | 0.3 | 0.3 | 0 | 0 | 549 of 549 | 568 of 568 | 148 | 151 | 0 / 0 |
| erasureWhileConnected | 0.3 | 0.3 | 0 | 0 | 48 of 52 | 70 of 70 | 36 | 40 | 0 / 0 |
| scopedIdPlayer | 0.3 | 0.3 | 0 | 0 | 352 of 352 | 360 of 360 | 0 | 0 | 0 / 0 |
| soup | 0.3 | 0.3 | 0 | 0 | 2186 of 2186 | 2138 of 2138 | 0 | 0 | 0 / 0 |

Coins destroyed and items lost include what the test game itself loses when a chest write fails
during an outage: it debits the profile first and cannot tell whether the write landed. That part
does not depend on the library, which is why the outage rows barely move between the two columns.

Other measures, the same in both configurations unless said:

| Measure | Result |
|---|---|
| Failed loads | 0 in every scenario of the earlier bench but `soup` (4 of 2779 with 300 s, 3 of 2763 with 60 s). A load never gives up while the player is there: it waited 293 s through the five-minute outage and 3527 s through the one-hour outage. The failed loads of `corruptSlice`, `validateBrokenForAll`, `failingMigration`, `rollbackAfterPartialMigration` and `placesPublishedApart` are refusals by the test game, which validates and migrates by hand |
| Players sent away outside a shutdown | 0, except by those refusals and by the erasure (36 sessions in 40 seeds, 40 with 60 s: the session ends when the library finds its key gone) |
| Slowest takeover of a record whose holder is gone | 46.7 s (a request, then reads at 5, 15, 25, 35 and 45 s) |
| Slowest shutdown with 50 players and calls of 1 to 3 s | 3.7 s (300 s), 3.8 s (60 s); none killed at 30 s; no release left in flight; nothing lost |
| Writes that landed while the call raised | 120 in `releaseWrittenButErrored`, 143 (300 s) and 350 (60 s) in `repeatedSaveFailures`, 336 and 536 in `receiptReplay`. None led to a breach |
| Recognised later as its own write | not applicable: the record keeps no `lastSession`, so the library can only report `Failed` and write again |
| Releases that landed but were not reported saved | all of them (for instance 610 of 610 in `changeOfServer`), see below |
| Thread errors in the library or the game | 0 |

## What the read cache changed

The tables this file had before were measured at bench commit `2fa0c1d`, before the fake had a
read cache. They cannot be compared with the tables above line by line: since then the fake also
draws its budgets at the commit, starts a server with a larger budget and no longer enforces a
per-key throughput, and the bench itself grew (a trade among the ordinary actions, 28 scenarios,
the rules of P2 after a failed save, P3 and P4 on a clean hand-off, and others). To isolate the
cache, the forty seeds were run twice on the bench of today, cache on and cache off
(`--cache off`), for both configurations.

**The cache changes no verdict.** With it on or off:

- the same scenarios are clean, in both configurations: `changeOfServer`,
  `rapidRejoinSameServer`, `rejoinOldPlayerReferenced`, `releaseWrittenButErrored`,
  `unnoticedDeparture`, `gameUpdate`, `failedRead`, `shutdownFiftyPlayers`,
  `shutdownDuringPurchase`, `ordinaryActionSpam`, `corruptSlice`, `validateBrokenForAll`,
  `unknownSliceKept`, `rollbackAfterPartialMigration`, `placesPublishedApart`, `scopedIdPlayer`;
- the same requirement ids are breached in every other scenario, with one exception: one P3 in
  one seed of `frozenServer` with 300 s (seed 9), cache on only;
- P1, E1, E2, E4, E5 and T5 are never breached. In particular **no stale cached value was ever
  committed**: a transform that was first given a cached value was run again by the fake, as on
  the real service, and ProfileStore's own check of the session in the value did the rest.

**What moves is within the noise of forty seeds**, because a cached read takes no time and so
shifts every interleaving that follows:

| Measure (300 s unless said) | Cache on | Cache off |
|---|---|---|
| `lostReleaseMessage`, stale window max / median | 197.1 / 87.5 s, 35 seeds | 175.8 / 66.1 s, 38 seeds |
| `massDepartures`, stale window max / median | 204.5 / 48.2 s, 31 seeds | 169.7 / 48.0 s, 35 seeds |
| `clockSkew`, stale window max | 181.3 s, 11 seeds | 181.2 s, 10 seeds |
| `stolenReleasedThenOldWrites`, stale window max / median | 69.9 / 47.5 s | 71.9 / 49.5 s |
| `serverCrash`, data lost max / median | 266.5 / 142.5 s | 266.5 / 136.1 s |
| `frozenServer`, data lost max / median | 265.3 / 124.6 s | 199.1 / 110.5 s |
| `repeatedSaveFailures`, data lost max | 1079.3 s (60 s: 428.6 s) | 843.5 s (60 s: 643.3 s) |
| `dataStoreOutage1Hour`, data lost max | 1557.9 s | 1418.1 s |
| `soup`, failed loads and slowest load | 4 of 2779, 130.1 s (60 s: 3 of 2763, 194.7 s) | 2 of 2834, 191.0 s (60 s: 5 of 2759, 315.4 s) |
| Slowest takeover of a dead holder | 46.7 s | 46.7 s |
| Load through the five-minute outage | 293.0 s | 318.2 s |

No measure moves in one direction across scenarios and configurations. The one effect with a
cause is the load through an outage, a little shorter with the cache: the first read after the
service returns can be answered from a value cached just before.

**Against the earlier tables**, for what can still be compared (same story, same rule):

| Measure | Before (`2fa0c1d`, no cache) | Now (cache on) |
|---|---|---|
| `lostReleaseMessage`, P2 by a server that no longer holds the record | 520 in 32 seeds, window 235.6 / 59.0 s | 618 in 34 seeds, window 197.1 / 87.5 s |
| the same with 60 s | 9 in 6 seeds, window 11.3 s | 12 in 6 seeds, window 11.6 s |
| `massDepartures`, stale window max | 211.9 s (60 s: 13.8 s) | 204.5 s (60 s: 13.8 s) |
| `clockSkew`, seeds with a live holder taken | 9 (60 s: 8) | 11 (60 s: 9) |
| `serverCrash`, data lost max / median | 269.7 / 136.4 s (60 s: 62.5 / 44.1 s) | 266.5 / 142.5 s (60 s: 64.8 / 40.8 s) |
| `repeatedSaveFailures`, data lost max | 730.7 s (60 s: 419.3 s) | 1079.3 s (60 s: 428.6 s) |
| `dataStoreOutage1Hour`, data lost max | 1515.5 s (60 s: 1620.3 s) | 1557.9 s (60 s: 1666.3 s) |
| `giftThenCrash`, seeds with a duplicated gift | 39 (60 s: 37) | 40 (60 s: 37) |
| Slowest takeover of a dead holder | 46.7 s | 46.7 s |
| Failed loads in `soup` | 0 | 4 of 2779 (60 s: 3 of 2763) |
| Slowest shutdown with 50 players | 4.1 s (60 s: 5.3 s) | 3.7 s (60 s: 3.8 s) |

The picture is the one the four-seed check had announced: the scenarios that were clean stay
clean, the same ids are breached in the others, P1 never, and the durations stay within their
bounds (255 s for the stale window with 300 s, the save period for a crash). Two numbers moved
more than the others, and the cache is not the cause of either. The worst loss in
`repeatedSaveFailures` went from 731 s to 1079 s: it is the worst of forty seeds (the median is
236 s), and the cache-off run gives 844 s. And `soup` now has a few failed loads, which the
cache-off run has too; why has not been traced. The T1, T4 and I1 counts are higher throughout because a
trade done by hand is one more way to move value between two profiles.

## What it means for ProfileStore with Scribe's patches

**Sound, in every run:**

- **P1.** No write by a server that did not hold the record, in 3040 runs. The session counter
  never went down. After a record was taken and then released by the taker, the old holder's save
  found no lock and wrote nothing (`stolenReleasedThenOldWrites`): an absent lock is not taken for
  one's own.
- **E1.** Every save reported `Saved` was on the key with exactly that data, including under writes
  that landed while the call raised.
- **E2, T5.** No receipt was granted twice, and none was answered `PurchaseGranted` without being
  in the stored profile, with half the platform's answers lost, with writes raising after landing,
  on a server whose saves could not land (`receiptGrantImpossible`: always `NotProcessedYet`), and
  with a shutdown two seconds after six purchases on a slow data store
  (`shutdownDuringPurchase`). This relies on `SaveAwait`, which is Scribe's addition.
- **E4.** Shutdown with fifty players and a slow data store finished in under four seconds, waited
  for the releases already in flight, and lost nothing.
- **E5.** No load ever wrote over data it had failed to read, including when the server could
  neither read nor write the key for up to ninety seconds (`failedRead`: the load waited, 92 s at
  most, and found everything).
- **P4, clean cases.** Changing server, rejoining the same server within two seconds, rejoining
  while the previous Player object was still being handled, a release whose write landed but
  raised, and a game update that shuts two servers down while their players reconnect: no loss,
  no breach, in both configurations. The control `unnoticedDeparture` is clean too: when messaging
  works, the old holder releases before the new one takes.
- **A1.** Two thousand earns in a row yield nothing and cost no request.
- **S1, I4, with a careful game.** The library saves its data table whole, so a slice the game
  does not declare survives two servers (`unknownSliceKept`), and a record the game refuses to
  play on is released exactly as it was (`corruptSlice`, `validateBrokenForAll`). The refusal
  itself is the game's: ProfileStore validates nothing.
- **N1.** A thirteen digit id makes a key that reads back as its player.

**The holes, by requirement:**

- **P2, the stale holder.** When the release message is lost, the old server only learns from its
  next save of that profile. With 300 s it went on serving for up to 197 s (median 88 s), in 35
  seeds of 40, and let 618 value movements through in 34 of them; `massDepartures` shows 205 s.
  With 60 s the window drops to 12 s and 6 seeds, for a reason worth keeping: the request to
  release is also written in the key (`ForceLoadSession`), so a holder that saves within the 45 s
  the taker waits releases by itself. The window is not closed, it is as long as the save
  interval.
- **P2, the frozen server.** A server frozen long enough loses its records to the 45 s takeover.
  When it resumes it served the stale profile for up to 2.5 s (300 s) or 0.3 s (60 s) before a
  save or the handling of the departure ended the session, and in 26 seeds of 40 (18 with 60 s) a
  gift, a trade, a drop or a deposit went through in that time. If MessagingService delivers on
  resume (`frozenServerBuffered`), the window is too short to measure but 5 seeds still leak,
  because the threads resume in any order.
- **P2, nothing stops value moving.** A session whose save just failed goes on letting value out: nothing
  in the library stops value moving. `failedSaveThenTransfer` shows it in every seed (2805 movements
  with 300 s), and it is what the large P2 counts of the outages, of `serverLosesDataStore` and of
  `repeatedSaveFailures` are made of. In a game with no transfers this costs nothing more than the
  player's own progress; in a game with transfers it is what turns a failed save into a
  duplicate.
- **P3, taking from a live holder.** The takeover at 45 s does not depend on any sign of life.
  Whenever the holder did not hear the request, it was still serving when its record was taken:
  35 seeds of 40 in `lostReleaseMessage`, 31 in `massDepartures`, 40 in
  `stolenReleasedThenOldWrites` (6, 7 and 1 with 60 s, where the holder usually saves and
  releases within the 45 s). `ASSUME_DEAD` compares the wall clocks of two servers: with clocks
  off by several minutes (`clockSkew`), 11 seeds of 40 saw a live holder's record taken at once
  and without a message, leaving it stale for up to 181 s (30 s with 60 s). In
  `serverLosesDataStore` a live server that merely cannot write loses its players' records, with
  up to 319 s of their progress (241 s with 60 s). `renewalFailing` shows the same story with
  messaging working: the holder hears the request and ends its session, so it is not taken while
  serving, but the player loses up to 329 s (155 s with 60 s), since the holder could not save.
- **P5, the long outage.** Five minutes of outage lost nothing and sent nobody away. After an hour,
  up to 10 seeds of 40 ended with half-durable transfers and the worst lost 1558 s of play (1666 s
  with 60 s): once nothing has been written for 630 s the record counts as dead, so when the data
  stores come back the new server's load can land before the old server's pending release, take
  the record without waiting, and start from the last save before the outage. A shorter auto-save
  does not help here.
- **E3, what a crash costs.** Up to 267 s of play with 300 s (median 143 s), 65 s with 60 s
  (median 41 s). With writes failing four times in five for fifteen minutes and then a crash, up to
  1079 s (429 s with 60 s): a failed auto-save is not tried again before the next period.
- **E1, saying what a save did.** The answer to a release is not usable: the patched library
  reports `NotOwned` for its own successful final save (once that save has cleared the lock, the
  check it runs on the answer no longer finds the session in the key), so a release that landed and
  a session that was lost look the same. The adapter reports `Unknown`. A game that wants to know
  whether the last save landed has to call `SaveAwait` before `EndSession`.
- **E6, one player and the budget.** Nine hundred deposits asked for by one player in a minute
  emptied the request budget of the server in every seed (`tradeSpam`). The writes are the
  game's, to the chests; the point is that nothing between the player and the data store says no.
- **E7, a record that cannot be saved any more.** Once the profile holds more than 4 MB of notes,
  or one string that is not valid UTF-8, every save is refused by the data store, in every seed,
  for the rest of the session (380 and 383 refused writes with 300 s). The player goes on playing
  and loses it all: up to 609 s here, and as much as the session lasts. The record stays locked
  behind a session that cannot release, so the next server waits the full 46.6 s.
- **S2, a migration that fails half way.** The test game migrates in place, which is all a game
  can do on a table it is handed: the half that ran is saved by the release, in every seed, and
  the old build then refuses the record. ProfileStore has no notion of a migration; the breach is
  what its absence costs.
- **X5, erasure with the player connected.** `RemoveAsync` removes the key at once and never comes
  back to it: no session opened before the erasure wrote the player's data again. But the holder
  only finds out at its next save: it went on serving for up to 179 s (59 s with 60 s) and let
  600 value movements through (219), into other players' profiles and into the chests.
- **T1, T4, I1, transfers.** In every scenario where a session is lost with unsaved progress, value
  moved by hand between two keys ends up half durable. `giftThenCrash` alone duplicates a gift in
  40 seeds of 40 (37 with 60 s). A shorter auto-save divides the counts by about three and does
  not remove them. This is requirement T1 to T4 territory: it needs transfers the library knows
  about, which ProfileStore does not have.

**The 60 s setting, in one line:** it shrinks every window that is bounded by the save interval
(crash loss 267 s to 65 s, stale holder 197 s to 12 s, records taken from a live holder 35 seeds
to 6) at the price of five times as many auto-saves, and changes nothing that is not (takeover of
a live holder that cannot write, the long outage, when value can move, transfers).

## Checks on the numbers

- The stale window with a lost message has a theoretical bound of 255 s with 300 s (the save
  period minus the 45 s takeover): measured 197 s with the cache, 176 s without, 236 s on the
  earlier bench. KeepBlox's own bench measured 244.5 s on unpatched ProfileStore 1.0.3 for the
  same story.
- The takeover of a dead holder is five waits after the request (5, 10, 10, 10, 10 s) plus calls:
  measured 46.7 s, which is also what KeepBlox's bench reports (46.6 s).
- Crash loss is bounded by the save period plus one action: measured 267 s and 65 s.
- The P3 counts agree with the stale windows: `lostReleaseMessage`, `massDepartures` and
  `stolenReleasedThenOldWrites` have one record taken from a live holder in 35, 31 and 40 seeds,
  and a stale window in 35, 31 and 40 seeds.
- `renewalFailing` was expected to breach P3 and does not. Traced on seed 1: the holder cannot
  write but still hears the request on MessagingService and ends its session 0.4 s after the
  taker asked, 46 s before the takeover. The scenario is there for a library that does not use
  messaging.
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
where two servers hold a profile at once (614 times in `lostReleaseMessage`, with a stale window of
up to 858 s), E4 in every seed of the shutdown (320 releases cut), E5 in 19 seeds of the
five-minute outage, T5 in 21 seeds of each outage, and P4 in every seed of a plain rejoin of the
same server or of a game update, with up to 40 s of play lost. It plays on a corrupt record and
replaces it (I4, every seed of `corruptSlice`), drops a slice it does not know (S1, every seed)
and saves half a migration (S2, every seed). With its two-write "transaction"
(`--adapter naive-transact`), `transactionInterleaved` breaches T2 in 16 seeds of 40.

With its modules (`--adapter naive-modules`), every scenario of a module runs and its invariant is
breached where the module is naive, in forty seeds of forty unless said: T3 in `replayedDelivery`
(168 gifts credited twice or lost) and in `lateRedelivery`, T6 in `refund`, X1 in
`switchOffDuringTrade` (1585 trades through a switch that was off), X5 in
`erasureWhileConnected`, N4 in `isolatedTester`, N5 in `nameVersionChanged`, I2 in
`conservationAudit`, T3 in 17 seeds of `floodedInbox`. Three rules are not breached by any
adapter of the bench and are proved by a spec on a hand-made history instead: A1, I3 and a record
left prepared for a transaction (T6). The checks bite.

## Violations by rule

Over the forty seeds, for every scenario with a breach.

#### profilestore
- `serverCrash`: I1: unique item in more than one container x94; T1: credit durable without its debit (value duplicated) x398; T4: credit durable without its debit (value duplicated) x537
- `frozenServer`: I1: unique item in more than one container x72; P2: value left through a server that no longer holds the record x33; P3: a record was taken from a holder that still served it x1; T1: credit durable without its debit (value duplicated) x449; T4: credit durable without its debit (value duplicated) x274
- `frozenServerBuffered`: I1: unique item in more than one container x72; P2: value left through a server that no longer holds the record x5; T1: credit durable without its debit (value duplicated) x441; T4: credit durable without its debit (value duplicated) x269
- `lostReleaseMessage`: I1: unique item in more than one container x76; P2: value left through a server that no longer holds the record x618; P3: a record was taken from a holder that still served it x35; T1: credit durable without its debit (value duplicated) x569; T4: credit durable without its debit (value duplicated) x285
- `clockSkew`: I1: unique item in more than one container x12; P2: value left through a server that no longer holds the record x243; P3: a record was taken from a holder that still served it x11; T1: credit durable without its debit (value duplicated) x201; T4: credit durable without its debit (value duplicated) x94
- `renewalFailing`: I1: unique item in more than one container x28; P2: value left a record whose last save had not succeeded x6206; T1: credit durable without its debit (value duplicated) x390; T4: credit durable without its debit (value duplicated) x124
- `stolenReleasedThenOldWrites`: I1: unique item in more than one container x4; P2: value left through a server that no longer holds the record x350; P3: a record was taken from a holder that still served it x40; T1: credit durable without its debit (value duplicated) x457; T4: credit durable without its debit (value duplicated) x225
- `massDepartures`: I1: unique item in more than one container x206; P2: value left through a server that no longer holds the record x416; P3: a record was taken from a holder that still served it x31; T1: credit durable without its debit (value duplicated) x426; T4: credit durable without its debit (value duplicated) x259
- `repeatedSaveFailures`: I1: unique item in more than one container x78; P2: value left a record whose last save had not succeeded x9073; T1: credit durable without its debit (value duplicated) x679; T4: credit durable without its debit (value duplicated) x500
- `failedSaveThenTransfer`: P2: value left a record whose last save had not succeeded x2805
- `serverLosesDataStore`: I1: unique item in more than one container x23; P2: value left a record whose last save had not succeeded x11597; T1: credit durable without its debit (value duplicated) x580; T4: credit durable without its debit (value duplicated) x146
- `dataStoreOutage5Min`: P2: value left a record whose last save had not succeeded x7995
- `dataStoreOutage1Hour`: I1: unique item in more than one container x6; P2: value left a record whose last save had not succeeded x100194; T1: credit durable without its debit (value duplicated) x603; T4: credit durable without its debit (value duplicated) x22
- `tradeSpam`: E6: the actions of one player emptied the request budget of the server x40; P2: value left a record whose last save had not succeeded x243
- `unboundedList`: E7: the data store refused a value of the profile store x380; I1: unique item in more than one container x54; P2: value left a record whose last save had not succeeded x2436; T1: credit durable without its debit (value duplicated) x1652; T4: credit durable without its debit (value duplicated) x792
- `refusedString`: E7: the data store refused a value of the profile store x383; I1: unique item in more than one container x23; P2: value left a record whose last save had not succeeded x2283; T1: credit durable without its debit (value duplicated) x1545; T4: credit durable without its debit (value duplicated) x748
- `giftThenCrash`: I1: unique item in more than one container x6; T1: credit durable without its debit (value duplicated) x370; T4: credit durable without its debit (value duplicated) x123
- `receiptReplay`: P2: value left a record whose last save had not succeeded x1702
- `receiptGrantImpossible`: I1: unique item in more than one container x8; P2: value left a record whose last save had not succeeded x770; T1: credit durable without its debit (value duplicated) x143; T4: credit durable without its debit (value duplicated) x215
- `failingMigration`: S2: a refused load changed the record x80
- `erasureWhileConnected`: P2: value left through a server that no longer holds the record x600
- `soup`: I1: unique item in more than one container x262; P2: value left a record whose last save had not succeeded x2265; T1: credit durable without its debit (value duplicated) x443; T4: credit durable without its debit (value duplicated) x597
#### profilestore-60
- `serverCrash`: I1: unique item in more than one container x54; T1: credit durable without its debit (value duplicated) x121; T4: credit durable without its debit (value duplicated) x163
- `frozenServer`: I1: unique item in more than one container x45; P2: value left through a server that no longer holds the record x19; T1: credit durable without its debit (value duplicated) x112; T4: credit durable without its debit (value duplicated) x87
- `frozenServerBuffered`: I1: unique item in more than one container x44; P2: value left through a server that no longer holds the record x5; T1: credit durable without its debit (value duplicated) x107; T4: credit durable without its debit (value duplicated) x82
- `lostReleaseMessage`: I1: unique item in more than one container x3; P2: value left through a server that no longer holds the record x12; P3: a record was taken from a holder that still served it x6; T1: credit durable without its debit (value duplicated) x22; T4: credit durable without its debit (value duplicated) x13
- `clockSkew`: I1: unique item in more than one container x8; P2: value left through a server that no longer holds the record x34; P3: a record was taken from a holder that still served it x9; T1: credit durable without its debit (value duplicated) x36; T4: credit durable without its debit (value duplicated) x14
- `renewalFailing`: I1: unique item in more than one container x32; P2: value left a record whose last save had not succeeded x6470; T1: credit durable without its debit (value duplicated) x226; T4: credit durable without its debit (value duplicated) x30
- `stolenReleasedThenOldWrites`: P3: a record was taken from a holder that still served it x1; T1: credit durable without its debit (value duplicated) x11; T4: credit durable without its debit (value duplicated) x3
- `massDepartures`: I1: unique item in more than one container x22; P2: value left through a server that no longer holds the record x11; P3: a record was taken from a holder that still served it x7; T1: credit durable without its debit (value duplicated) x33; T4: credit durable without its debit (value duplicated) x18
- `repeatedSaveFailures`: I1: unique item in more than one container x61; P2: value left a record whose last save had not succeeded x8787; T1: credit durable without its debit (value duplicated) x207; T4: credit durable without its debit (value duplicated) x171
- `failedSaveThenTransfer`: P2: value left a record whose last save had not succeeded x2391
- `serverLosesDataStore`: I1: unique item in more than one container x23; P2: value left a record whose last save had not succeeded x11618; T1: credit durable without its debit (value duplicated) x355; T4: credit durable without its debit (value duplicated) x49
- `dataStoreOutage5Min`: P2: value left a record whose last save had not succeeded x8333
- `dataStoreOutage1Hour`: I1: unique item in more than one container x4; P2: value left a record whose last save had not succeeded x101699; T1: credit durable without its debit (value duplicated) x702; T4: credit durable without its debit (value duplicated) x9
- `tradeSpam`: E6: the actions of one player emptied the request budget of the server x40; P2: value left a record whose last save had not succeeded x2953
- `unboundedList`: E7: the data store refused a value of the profile store x618; I1: unique item in more than one container x81; P2: value left a record whose last save had not succeeded x2978; T1: credit durable without its debit (value duplicated) x1441; T4: credit durable without its debit (value duplicated) x758
- `refusedString`: E7: the data store refused a value of the profile store x605; I1: unique item in more than one container x60; P2: value left a record whose last save had not succeeded x2779; T1: credit durable without its debit (value duplicated) x1385; T4: credit durable without its debit (value duplicated) x695
- `giftThenCrash`: I1: unique item in more than one container x4; T1: credit durable without its debit (value duplicated) x191; T4: credit durable without its debit (value duplicated) x30
- `receiptReplay`: P2: value left a record whose last save had not succeeded x2024
- `receiptGrantImpossible`: I1: unique item in more than one container x6; P2: value left a record whose last save had not succeeded x1073; T1: credit durable without its debit (value duplicated) x76; T4: credit durable without its debit (value duplicated) x73
- `failingMigration`: S2: a refused load changed the record x80
- `erasureWhileConnected`: P2: value left through a server that no longer holds the record x219
- `soup`: I1: unique item in more than one container x98; P2: value left a record whose last save had not succeeded x4034; T1: credit durable without its debit (value duplicated) x186; T4: credit durable without its debit (value duplicated) x264

## Seeds to replay

Every seed in which a requirement was breached, by configuration. For example:
`lune run bench -- replay lostReleaseMessage 3 --adapter profilestore`.

#### profilestore
- `serverCrash` I1: 1 2 4 5 9 10 11 14 15 16 17 18 19 21 24 27 28 29 30 31 34 35 36 37 38 39 40
- `serverCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverCrash` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `frozenServer` I1: 1 4 5 7 8 10 11 14 15 16 17 19 21 23 24 25 29 30 31 34 35 36 37 38
- `frozenServer` P2: 1 2 3 5 6 7 9 11 12 14 16 17 22 23 24 27 28 29 30 31 32 34 35 36 39 40
- `frozenServer` P3: 9
- `frozenServer` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `frozenServer` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `frozenServerBuffered` I1: 1 2 4 5 7 9 10 11 14 15 16 17 19 21 23 24 29 31 34 35 36 37 38 39
- `frozenServerBuffered` P2: 5 6 11 31 36
- `frozenServerBuffered` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `frozenServerBuffered` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `lostReleaseMessage` I1: 1 2 10 13 14 15 16 17 18 19 23 24 25 28 31 34 35 37 38 39 40
- `lostReleaseMessage` P2: 1 2 3 5 6 7 8 10 11 12 13 14 15 16 17 18 19 22 23 24 25 26 27 28 30 31 32 33 35 36 37 38 39 40
- `lostReleaseMessage` P3: 1 2 3 5 6 7 8 10 11 12 13 14 15 16 17 18 19 22 23 24 25 26 27 28 30 31 32 33 34 35 36 37 38 39 40
- `lostReleaseMessage` T1: 1 2 3 5 6 7 8 10 11 12 13 14 15 16 17 18 19 22 23 24 25 26 27 28 30 31 32 33 34 35 36 37 38 39 40
- `lostReleaseMessage` T4: 1 2 3 5 6 7 8 10 11 12 13 14 15 16 17 18 19 22 23 24 25 26 27 28 30 31 32 33 34 35 36 37 38 39 40
- `clockSkew` I1: 4 7 8 27
- `clockSkew` P2: 3 4 5 6 7 8 18 22 27 30 33
- `clockSkew` P3: 3 4 5 6 7 8 18 22 27 30 33
- `clockSkew` T1: 3 4 5 6 7 8 18 22 27 30 33
- `clockSkew` T4: 3 4 5 6 7 8 18 22 27 30 33
- `renewalFailing` I1: 2 7 9 10 13 16 18 19 21 24 28 29 32 34 37
- `renewalFailing` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `renewalFailing` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `renewalFailing` T4: 1 2 3 5 6 8 9 10 11 12 13 16 17 18 19 20 21 22 23 24 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `stolenReleasedThenOldWrites` I1: 10 14 15 16
- `stolenReleasedThenOldWrites` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `stolenReleasedThenOldWrites` P3: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `stolenReleasedThenOldWrites` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `stolenReleasedThenOldWrites` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `massDepartures` I1: 1 2 3 4 5 6 7 8 9 10 13 14 15 17 18 19 20 22 23 24 25 26 27 29 31 33 34 35 36 38 39
- `massDepartures` P2: 1 2 3 4 5 6 7 8 9 10 13 14 15 17 18 19 20 22 23 24 25 26 27 29 31 33 34 35 36 38 39
- `massDepartures` P3: 1 2 3 4 5 6 7 8 9 10 13 14 15 17 18 19 20 22 23 24 25 26 27 29 31 33 34 35 36 38 39
- `massDepartures` T1: 1 2 3 4 5 6 7 8 9 10 13 14 15 17 18 19 20 22 23 24 25 26 27 29 31 33 34 35 36 38 39
- `massDepartures` T4: 1 2 3 4 5 6 7 8 9 10 13 14 15 17 18 19 20 22 23 24 25 26 27 29 31 33 34 35 36 38 39
- `repeatedSaveFailures` I1: 5 7 12 15 16 17 20 21 22 25 26 28 29 30 31 32 35 36 37 38
- `repeatedSaveFailures` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `repeatedSaveFailures` T1: 5 7 8 12 15 16 17 20 21 22 25 26 28 29 30 31 32 35 36 37 38 39
- `repeatedSaveFailures` T4: 5 7 8 12 15 16 17 20 21 22 25 26 28 29 30 31 32 35 36 37 38 39
- `failedSaveThenTransfer` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` I1: 2 4 9 10 14 18 24 28 31 37 40
- `serverLosesDataStore` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 32 33 35 36 37 38 39
- `dataStoreOutage5Min` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `dataStoreOutage1Hour` I1: 4 12 19 25
- `dataStoreOutage1Hour` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `dataStoreOutage1Hour` T1: 3 4 7 12 13 19 25 29 40
- `dataStoreOutage1Hour` T4: 3 4 7 13 19 25 40
- `tradeSpam` E6: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `tradeSpam` P2: 5 13 30
- `unboundedList` E7: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `unboundedList` I1: 1 3 4 6 8 10 12 14 20 21 24 28 31 34 35 38 39 40
- `unboundedList` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `unboundedList` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `unboundedList` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` E7: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` I1: 2 4 10 24 31 34 35 37
- `refusedString` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `giftThenCrash` I1: 4 24 31 34 37
- `giftThenCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `giftThenCrash` T4: 1 2 4 6 7 9 10 11 12 13 16 17 18 19 20 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `receiptReplay` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `receiptGrantImpossible` I1: 4 16 21 28 31 37
- `receiptGrantImpossible` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `receiptGrantImpossible` T1: 1 2 4 7 9 10 14 15 16 17 19 21 24 27 29 32 33 34 35 36 37 40
- `receiptGrantImpossible` T4: 1 2 3 4 5 6 7 8 9 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `failingMigration` S2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `erasureWhileConnected` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `soup` I1: 1 2 3 5 7 8 9 11 12 13 14 15 16 17 18 19 20 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `soup` P2: 1 2 3 4 5 6 7 8 10 11 12 13 14 15 17 18 19 21 22 23 24 25 26 27 28 29 30 32 33 34 35 36 37 38 39
- `soup` T1: 2 3 4 5 7 8 9 11 12 13 14 15 17 18 19 20 22 23 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `soup` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
#### profilestore-60
- `serverCrash` I1: 2 4 5 7 9 10 11 12 14 15 16 17 18 20 21 23 24 25 26 27 28 31 33 34 35 36 37 39 40
- `serverCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 25 26 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverCrash` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 32 33 34 35 36 37 38 39 40
- `frozenServer` I1: 1 2 3 4 5 6 7 10 11 15 16 19 20 21 25 28 29 30 34 36 37 38 40
- `frozenServer` P2: 2 3 4 7 8 9 17 19 20 21 23 24 27 28 32 34 36 37
- `frozenServer` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 32 34 35 36 37 38 40
- `frozenServer` T4: 1 2 3 4 5 7 8 10 11 12 13 16 17 19 20 21 22 23 24 27 29 30 32 34 36 37 38 39 40
- `frozenServerBuffered` I1: 1 2 3 4 5 6 7 9 10 11 15 16 17 19 20 21 22 25 26 28 29 30 31 36 37 38 40
- `frozenServerBuffered` P2: 4 24 26 29 38
- `frozenServerBuffered` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 32 34 35 36 37 38 40
- `frozenServerBuffered` T4: 1 2 3 4 5 7 8 10 11 12 13 16 17 19 20 21 22 23 24 26 27 29 30 32 34 36 37 38 39 40
- `lostReleaseMessage` I1: 15
- `lostReleaseMessage` P2: 2 13 15 31 33 38
- `lostReleaseMessage` P3: 2 13 15 31 33 38
- `lostReleaseMessage` T1: 2 13 15 31 33 38
- `lostReleaseMessage` T4: 2 13 15 31 33 38
- `clockSkew` I1: 4 5 7 8 27
- `clockSkew` P2: 4 5 6 7 8 18 22 27
- `clockSkew` P3: 3 4 5 6 7 8 18 22 27
- `clockSkew` T1: 3 4 5 6 7 8 18 22 27
- `clockSkew` T4: 3 6 7 8 18 22
- `renewalFailing` I1: 1 5 6 7 9 10 11 15 16 17 18 21 24 29 30 31 32 34 35 36 37 38
- `renewalFailing` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `renewalFailing` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `renewalFailing` T4: 1 2 4 8 9 10 13 14 15 16 18 19 21 27 29 31 35 38 39
- `stolenReleasedThenOldWrites` P3: 2
- `stolenReleasedThenOldWrites` T1: 2
- `stolenReleasedThenOldWrites` T4: 2
- `massDepartures` I1: 4 5 6 28 36 40
- `massDepartures` P2: 4 6 28 36
- `massDepartures` P3: 4 5 6 28 36 37 40
- `massDepartures` T1: 4 5 6 28 36 37 40
- `massDepartures` T4: 4 5 6 28 36 37 40
- `repeatedSaveFailures` I1: 2 3 6 8 9 10 12 14 16 18 20 21 24 25 29 31 32 33 34
- `repeatedSaveFailures` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `repeatedSaveFailures` T1: 2 3 6 8 9 10 12 14 15 16 18 20 21 22 23 24 25 26 29 31 32 33 34 36 38 39
- `repeatedSaveFailures` T4: 2 3 6 8 9 10 12 14 15 16 18 20 21 22 23 24 25 29 31 32 33 34 36 38 39
- `failedSaveThenTransfer` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` I1: 4 7 9 10 11 12 14 16 19 21 24 31 34 35 36 37 39
- `serverLosesDataStore` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `serverLosesDataStore` T4: 1 2 4 5 7 8 11 12 13 14 15 19 20 21 24 25 26 27 28 29 30 32 33 35 36 39 40
- `dataStoreOutage5Min` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `dataStoreOutage1Hour` I1: 7 10 19 20
- `dataStoreOutage1Hour` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `dataStoreOutage1Hour` T1: 3 6 7 10 19 20 23 30 31 34
- `dataStoreOutage1Hour` T4: 6 7 10 19 20 23 34
- `tradeSpam` E6: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `tradeSpam` P2: 1 3 4 5 6 7 9 11 15 17 19 23 24 27 29 30 32 33 34 35 36 37 38
- `unboundedList` E7: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `unboundedList` I1: 1 2 3 4 5 6 8 9 10 13 14 16 17 18 19 20 21 22 23 24 25 28 31 32 33 34 35 36 37 38
- `unboundedList` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `unboundedList` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `unboundedList` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` E7: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` I1: 1 4 7 9 10 11 14 16 17 24 26 28 29 30 31 32 34 35 36 37 38 40
- `refusedString` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `refusedString` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `giftThenCrash` I1: 4 10 31 38
- `giftThenCrash` T1: 1 2 3 4 5 6 7 8 9 10 11 12 14 15 16 17 18 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 40
- `giftThenCrash` T4: 1 4 7 11 14 15 17 18 20 22 26 27 29 31 32 33 34 37 38 40
- `receiptReplay` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `receiptGrantImpossible` I1: 1 9 16 19 24 37
- `receiptGrantImpossible` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `receiptGrantImpossible` T1: 2 3 4 5 6 7 9 10 11 12 13 14 15 16 17 18 19 20 22 23 24 25 26 27 28 30 31 33 34 35 36 37 38 39 40
- `receiptGrantImpossible` T4: 1 2 4 5 6 7 8 9 10 11 12 13 15 16 18 19 20 21 24 25 26 27 28 29 30 32 34 35 36 37 38 39
- `failingMigration` S2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40
- `erasureWhileConnected` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 15 16 17 18 19 21 22 23 24 25 26 27 28 29 30 31 32 34 36 37 38 39 40
- `soup` I1: 1 3 4 5 6 7 8 9 11 12 14 17 19 20 23 24 25 26 27 28 29 30 31 34 35 36 38 40
- `soup` P2: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 33 34 35 36 37 38 39 40
- `soup` T1: 1 2 3 4 5 6 7 8 9 10 11 12 13 15 16 17 18 19 20 22 23 24 25 26 27 29 30 31 33 34 35 36 37 38 40
- `soup` T4: 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 22 23 24 25 26 27 28 29 30 32 33 34 35 36 38 40
