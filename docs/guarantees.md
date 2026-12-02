# Guarantees

What the library promises, which test proves each promise, and what no Roblox data library can promise at all. The complete list, with the means behind each guarantee, is in the [requirements](requirements.md); this page is the short version for a game developer.

## How a guarantee is proved

A guarantee counts as kept when a scenario of the **fault-injection bench** passes, not when the code compiles. The bench is a deterministic simulation in Lune of a Roblox experience: several game servers, the data stores, messaging, players and purchases, in virtual time. It injects the failures real servers meet (write conflicts, throttling, a write that lands but returns an error, frozen and resumed servers, skewed clocks, outages), then checks invariants on the whole recorded history. The same seed gives the same history, byte for byte, so every failure can be replayed. See [The bench](bench.md).

Two other proofs back the bench:

- **TLA+ models** of the session handover and of the transfers, checked with TLC: eight models pass, the largest over 73 million distinct states, and 21 deliberately broken variants each fail as they must. The models found five holes, each fixed in the design before the code was written.
- **A conformance suite** shared by the fake DataStore of the bench and the real service, run on Roblox through Open Cloud. A difference between the two would prove the simulation lies.

!!! info "Where the proof stands"
    The core runs on the bench with its receipts and its transfers (`lune run bench -- sweep --adapter kura`). In the forty-seed sweep of 2026-12-01, the only violations are of T1 and I1, in nine scenarios where the test game still moves trades and dropped items by hand on two keys ([The bench](bench.md)). Trades and dropped items are proved by their own scenarios ([Transactions](transactions.md), [Transfers](transfers.md)). The tables will be published here once the bench has fixed the parameters of the protocol (lease, margins, renewal period). The core's protocol also ran on live Roblox servers ([requirements, section 0](requirements.md#0-platform-constraints)): a simulated bench only tests its own simulations. No game with live players runs on the library yet.

## Every game: the core

| The library promises | Requirement | Scenarios that prove it |
|---|---|---|
| **Two servers never both write a player's data.** A server that lost a record cannot write it, even if it does not know yet. An absent lock is never taken for one's own. | [P1](requirements.md#2-ownership-of-a-record-core) | `stolenReleasedThenOldWrites`, `frozenServer`, `lostReleaseMessage`. Invariant: no write by a non-owner. |
| **A server that lost ownership, or whose save fails, stops letting value out**, while the player keeps playing. | [P2](requirements.md#2-ownership-of-a-record-core) | `frozenServer`, `frozenServerBuffered`, `lostReleaseMessage`, `serverLosesDataStore`. Measure: the stale-serving window must be zero. |
| **A live server's player is never taken from it**, whatever the clocks of the servers say. | [P3](requirements.md#2-ownership-of-a-record-core) | `clockSkew` (wall clocks off by up to ten minutes), `serverLosesDataStore`, `frozenServer`. |
| **A player who changes server finds everything**, including on a quick return to the same server. | [P4](requirements.md#2-ownership-of-a-record-core) | `changeOfServer`, `rapidRejoinSameServer`, `rejoinOldPlayerReferenced`, `releaseWrittenButErrored`. |
| **An outage neither kicks the players in a session nor loses data.** | [P5](requirements.md#2-ownership-of-a-record-core) | `dataStoreOutage5Min`, `dataStoreOutage1Hour`. |
| **A value served by the read cache never ends a session, refuses a load or shortens a takeover.** | [P7](requirements.md#2-ownership-of-a-record-core) | The fake's read cache in every scenario; `staleCacheCommit` on the real service. |
| **A save says what it did**: `Saved` means the data is in the key. | [E1](requirements.md#3-writes-and-saves) | `releaseWrittenButErrored`, `repeatedSaveFailures`. Invariant: declared saved means present in the key. |
| **A retry never applies twice**, and a late copy of an old write changes nothing. | [E2](requirements.md#3-writes-and-saves) | `repeatedSaveFailures`, `receiptReplay`. |
| **Every profile is saved regularly**; a crash loses at most one renewal period. | [E3](requirements.md#3-writes-and-saves) | `serverCrash`, `massDepartures`, `repeatedSaveFailures`. |
| **Shutdown saves everything that can be saved**, including releases already in flight. | [E4](requirements.md#3-writes-and-saves) | `shutdownFiftyPlayers`, `shutdownDuringPurchase`. |
| **A failed load destroys nothing**: a default is never written over existing data. | [E5](requirements.md#3-writes-and-saves) | `dataStoreOutage5Min`, `dataStoreOutage1Hour`. |
| **Corrupt data neither spreads nor is erased**: a slice holding value is never reset to its default. | [I4](requirements.md#5-integrity-and-detection) | Specs of the load. The circuit breaker that stops loads when every load fails is not built yet. |

## Games that sell or move value: the modules

| The library promises | Requirement | Scenarios that prove it |
|---|---|---|
| **A purchase is never lost and never granted twice.** `PurchaseGranted` is answered only once the grant is saved. | [T5](requirements.md#4-movements-of-value) | `receiptReplay`, `receiptGrantImpossible`, `shutdownDuringPurchase`, and seeded stories in the module's specs. |
| **A gift's debit is durable before its credit**, even when the sender's server crashes. A dropped item belongs to a key at every instant. | [T1](requirements.md#4-movements-of-value) | `giftThenCrash`, `dropThenDropperCrashes`, `dropReturns`. |
| **A gift is delivered exactly once**, in the order sent, and a credit that cannot be applied is parked, never lost. | [T3](requirements.md#4-movements-of-value) | `lateRedelivery`, `inboxFlood`, `outOfOrderDelivery`, `parkedCredit`, `transferSoup`, `purgeUnderLoad`. |
| **A trade is all or nothing.** In version 1, between records held by one server. | [T2](requirements.md#4-movements-of-value) | `transactionInterleaved`: a crash, a concurrent writer or a contender at every step. |
| **A unique item is in one place**, a bag or an entry on its way. | [I1](requirements.md#5-integrity-and-detection) | An invariant of every transfer scenario. |

The transfer scenarios passed seeds 1 to 40 with no violation, 11,161 transfers in 320 runs, on the stand-in host. The details, and the mutation run that checked the tests bite, are in [Transfers, proof](transfers.md#results).

## What no Roblox library can guarantee

Some failures cannot be prevented with what Roblox offers today: DataStore has no transaction across keys and no lock, servers have no shared clock, and a server can freeze at any instant. These are to be detected and repaired, not promised, by this library or any other:

- **A frozen server that changes, in memory, something no key fences.** If your game hands out value outside the library (a reward given straight to another system, a message to another server), a server that froze and wakes up may act on stale memory before it hears it lost the player. Value that goes through the library [moves only while this server is sure it owns the record](concepts/moving-value.md); value that does not has no such guard.
- **The states in the middle of a transaction between keys.** A trade is all or nothing in the end, but for about a second the slices it touches are reserved, and another server reading a key in that second sees it prepared, not finished.
- **The outcome of a write whose error is ambiguous, until the next read.** A DataStore call can fail and still have written. The library reports `Unknown` and settles it at the next write; it cannot know sooner.
- **History.** DataStore keeps one version per key and per UTC hour, for 30 days. Up to an hour of history per key can be missing from a restore, and anything older than 30 days is gone unless the game keeps its own copies.
- **Duplication born from a bug in the game's own logic.** An operation that gives coins it should not give is applied as written. Only the audit events and the switches catch it, after the fact.
- **A refund Roblox notified while the game's webhook endpoint was down.** Roblox does not send it again, so the withdrawal never reaches the record.
- **The progress since the last save of a server closed without `BindToClose`**, such as a moderation shutdown. It counts as a crash: the loss is bounded by one renewal period, and the record is taken over after its lease.

And for this library in particular, version 1:

- trades only between records held by one server; value that crosses servers goes through the inbox;
- no sweeper runs unattended: a gift whose sender's server crashed is delivered at the sender's next load, or by a tool given a list of keys;
- no `shared` mode yet, so no custom leaderboards or global counters through the library;
- every parameter (lease, renewal period, load timeout) is a starting value until the bench fixes it.
