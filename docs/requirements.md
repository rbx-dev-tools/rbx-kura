# Requirements

What the library must guarantee, prevent, detect and repair, for every game that uses it.

Each requirement states a guarantee, the means that keeps it, the test that proves it, and **for whom** it applies. A simple game must get a simple library: the heavy protections switch on only where a game needs them. Nothing counts as done until its test exists.

**Revision:** version 4, 2026-11-30 (after the study of ten more libraries and six DevForum threads).

## Contents

- [Terms](#terms)
- [Core and modules](#core-and-modules)
- [0. Platform constraints](#0-platform-constraints)
- [1. What the developer sees](#1-what-the-developer-sees-core)
- [2. Ownership of a record](#2-ownership-of-a-record-core)
- [3. Writes and saves](#3-writes-and-saves)
- [4. Movements of value](#4-movements-of-value)
- [5. Integrity and detection](#5-integrity-and-detection)
- [6. Schema and deployments](#6-schema-and-deployments)
- [7. Operations and repair](#7-operations-and-repair-for-release)
- [8. Proofs and adoption](#8-proofs-and-adoption)
- [9. Player identity and store naming](#9-player-identity-and-store-naming-core)
- [10. What no Roblox library can guarantee](#10-what-no-roblox-library-can-guarantee)
- [Credits](#credits)

## Terms

| Term | Meaning |
|---|---|
| Record | The value stored under one DataStore key: a player's profile, or a piece of a saved world. |
| Slice | The part of a player's record that one feature declares and owns (its coins, its inventory, its settings). All slices of a player live in one key. |
| Update | A plain change to a slice, made in memory and written by the next save. |
| Operation | A named pure function that changes data and declares a source, a destination and amounts. Anything that moves value out of a record is an operation. |
| Total | A quantity a slice declares as value (`totals`), so the library can tell when a write makes it go down. |
| Transfer | Value passing from one player or key to another: a gift, an item dropped and picked up by someone else, a deposit into another key, a trade. |
| Owner | The server that currently holds a record. Only the owner writes its owned data. |
| Epoch | A number stored in the key that increases every time ownership changes hands. A write carrying an old epoch is cancelled. |
| Renewal counter | A number stored in the key that the owner increases at each renewal. It shows another server that the owner is alive. |
| Lease | The owner's local right to let value leave the record. It has an expiry measured on the owner's own clock and is extended by each successful renewal. |
| Holder | The server that owns a record at the moment another server wants it. |
| Taker | The server that asks for a record held by another server. |
| Third-party zones | The parts of a record that servers other than the owner may write: the inbox, transaction entries, the release request and support orders. The owner's save merges them. |
| Freeze of value | The state of a record whose lease expired, whose save failed or whose save has an unknown outcome. Operations that move value out and the shop are refused. The player keeps playing. |

## Core and modules

One fact bounds everything else: **the player never writes their own data**. Every write goes through a server. The risks therefore come from three sources only:

1. outages, and servers that crash or freeze;
2. what the game lets pass from one player or key to another;
3. bugs in the game itself.

| Block | For whom | Requirements |
|---|---|---|
| **Core** | Every game | A1 to A8, P1 to P5, E1 to E5, I4, S1, S4, N1 to N5, X5 (simple form) |
| **Robux purchases** | Any game that sells developer products (nearly all) | T5, T6 (refunds) |
| **Transfers**: trades, gifts, dropped items, deposits into another key | Only games where value passes from one player or key to another | T1 to T4, T6 (orphans), E6 (per-player limit), I1, I5, X1 (channels) |
| **Player content** | Games that save free text, unbounded lists or builds | E7 |
| **Shared data** between servers | Custom leaderboards, global counters, guilds | `shared` mode (P6), not in version 1 |
| **Large economy** | Games with many players and many trades | I2, I3 |
| **Operations** | Any game in production. To set up for release, not before | S2, S3, X1 (base), X2, X3, X4 |

Before a game is released, the rule is: no migration, outdated data is wiped. S2 and S3 only make sense from release onwards.

## 0. Platform constraints

Checked against the official documentation on 2026-11-30: [error codes and limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits), [versioning, listing and caching](https://create.roblox.com/docs/cloud-services/data-stores/versioning-listing-and-caching).

- **Atomicity.** `UpdateAsync` is atomic on **one key only**. Its transform function is run again on a conflict, and returning `nil` cancels the write. An error can be returned although the write happened.
- **Budgets are per experience and shared with Open Cloud.** Reads: 300 + 40 × connected players per minute. Writes: 300 + 20 × connected players per minute. `UpdateAsync` counts as a read **and** a write. Per-server limits apply on top, with a queue of 30 requests, after which requests fail. Throughput per key: 4 MB per minute for writes.
- **Size and storage.** 4 MB per key. The latest versions of all keys are limited to 500 MB + 1 MB × players who ever played, with no expiry.
- **Versions.** One per key and **per UTC hour** (the first write of the hour). A version expires 30 days after it was overwritten. The latest version never expires.
- **Other services.** MemoryStore is not durable and has had real outages (2023 to 2025). MessagingService delivers at most once.
- **Clocks.** `os.time` differs from one server to another. `os.clock` only measures local durations. `UpdatedTime` is the clock of the DataStore service.
- **To verify on the real service** (observed by Geode, 2026-11-30). `UpdateAsync` may read the value from the 4-second cache. A transform that does not return the metadata and the `UserIds` erases them.
- **Servers.** They crash, they freeze, and they lose one service but not the others. `BindToClose` gives 30 seconds. The places of a universe are published separately. `TeleportData` comes from the client.

## 1. What the developer sees (core)

Five notions for daily use: **slice**, **read**, **update**, **operation**, **observe**.

| Id | Requirement |
|---|---|
| A1 | **Synchronous in memory.** Reading, updating and running an operation on a profile never yield. Two calls with no wait between them go out in the same save. Only transactions between keys, receipts and forced saves are asynchronous. |
| A2 | **A slice fits in a few lines.** `key` and `default` are required. `studio`, `validate` (derived from the default when missing), `totals`, `migrations` and `codec` are optional. Filling in missing fields from the template and keeping unknown slices are automatic. |
| A3 | **The machine recognises value leaving.** A write that lowers a declared total (`totals`) or that touches another key is an operation. A plain update that would do so is refused in Studio and in tests. A game with no `totals` has nothing to do. |
| A4 | **Named operations.** An operation is a pure function `(data, arguments) -> (new data or nil, result)` with a source, a destination and amounts. Operations feed analytics and leaderboards and, when the game has transfers, idempotency and audit. |
| A5 | **Signals.** Loaded, about to save, saved with its outcome, session lost, released. `changed` per slice, fired once per write, with the previous value and the name of the operation. A warning in Studio above a few writes per second. |
| A6 | **Readable results.** `{ ok, value }` or `{ ok = false, reason }`. A `pending` state can be observed, for asynchronous operations only. |
| A7 | **Strict Luau** with no `:: any` in game code. A slice is referred to by its typed handle. |
| A8 | **Loadable outside Roblox.** Services are injected, types live apart, and a synchronous simulated mode injects failures on demand. The failure injection ships to games so they can test their own operations (`failNext(..., "before" \| "after")`, an idea from DataStack). |

## 2. Ownership of a record (core)

| Id | Guarantee | Means | Test |
|---|---|---|---|
| P1 | Two servers never both write the owned data of the same record. | Owner, epoch and renewal counter are stored in the key. Every write is an `UpdateAsync` that cancels if the epoch changed. `SetAsync` is never used. The epoch never goes down, and **an absent lock is not one's own lock** (a flaw seen in Nevermore's DataStore: after a steal and then a release, the former holder wrote stale data again). The third-party zones (inbox, transactions, release request, support orders) may be written by others and are merged by the owner's save. A game with no transfers only has the release request. | Invariant: no write by a non-owner outside the third-party zones. Scenario: stolen, released, then written by the former holder. |
| P2 | A server that lost ownership, or whose save fails, no longer lets value leave. | A local lease, timed with `os.clock` read before the renewal is sent. An expired lease, a failed save or an unknown outcome freezes value: operations that move value out and the shop are refused, and the player keeps playing. **In a game with no transfers the freeze has no visible effect**: a stale server can only lose its own progress, because P1 refuses its writes. | Scenarios: frozen server; failed save followed by a transfer. |
| P3 | A taker never takes over from a live holder. | The takeover is conditional on a renewal counter that stayed unchanged for the lease duration plus a margin, measured on the taker's own clock. Ownership is never stolen on a date compared between servers. | Scenarios: skewed clocks; failing renewal. |
| P4 | A player who changes server finds everything. | The taker writes a release request in the key. The holder saves and releases in one write. The arriving server waits, with a bound longer than the 30 seconds of `BindToClose`, then takes over under P3. On the same server, a new load waits for the release already in flight. **No state is indexed by the `Player` instance**, always by the id (N1). | Scenarios: server change; quick return with the old `Player` still referenced; game update; release written but reported as an error. |
| P5 | A service outage neither kicks players nor loses data. | DataStore outage: freeze (P2) with no kick, and recovery with jitter when the service returns. Neither MemoryStore nor MessagingService is used in version 1. | Scenarios: DataStore down for 5 minutes; for 1 hour. |
| P6 | The ownership mode can be replaced later. | Version 1 has `session` only. The mode is an isolated component, so that `shared` (shared data) and then `native` (if Roblox ships a lock) can be added. The future `shared` mode splits in two: **convergent** data with no owner (idempotent merge, guarded by a version inside the transform) and data **of value** under a lease. Ordering is never based on the wall clock (lessons from server-sync). | Every scenario is run again for each new mode. |

## 3. Writes and saves

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| E1 | All | A save says what it did. | Four outcomes: `Saved`, `NotOwned`, `Failed`, `Unknown`. `Unknown` counts as a failure for the freeze until the next read. The record keeps `lastSession = { session, revision }`, so the next read recognises the server's own past write despite the error (an idea from Geode). | Invariant: declared saved means present in the key. |
| E2 | All (simple form). Reinforced with transfers | A retry never applies twice. | The writes of a profile are complete states, so replaying one has no effect. With transfers: an identifier per operation, and a sequence number per pair of source and target for deliveries. | Scenario: written but reported as an error. With transfers: late redelivery. |
| E3 | All | Every profile is saved regularly. | A deadline per profile, and a scheduled retry after a failure. | Scenarios: mass departures; repeated failures. |
| E4 | All | Shutdown saves everything that can be saved. | New operations stop, and saves run in parallel inside `BindToClose`, which also waits for the releases already in flight. A save never cancels a shutdown in progress (lessons from Nevermore's DataStore). | Scenario: 50 players, slow DataStore. |
| E5 | All | A failed load destroys nothing. | The player is sent away with a message. A template is never saved over existing data. | Scenario: failed read. |
| E6 | Mostly games with transfers, shared data or large profiles | Nobody empties everyone's budget. | By construction an ordinary action costs no request (A1). Only actions that write at once (trade, gift, deposit, forced save) have a per-player limit. Under pressure, releases and receipts go first. | Scenarios: spam of an ordinary action costs zero requests; spam of trades is limited. |
| E7 | Games that save content coming from the player | A record does not grow until it breaks. | A maximum size per slice, checked when the slice is modified. Player text is sanitised before it is stored. An alert on the average size per player. | Scenarios: unbounded text or list; string refused by DataStore. |

## 4. Movements of value

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| T1 | Games with gifts, dropped items another player can pick up, or trades | The debit is durable before the credit is, including on a single server. | Every transfer is an operation: the debit and a pending outgoing entry go in the same write of the source, and the credit follows and is idempotent. A dropped item belongs to a key, never to memory alone. | Scenario: A gives to B, B leaves and is saved, A's server crashes. |
| T2 | Games with trades | A trade is all or nothing. | DataForge's protocol with Ledger's named operations. An abort is written in the decision key, and **whoever lifts the lock of an undecided transaction writes the abort first** (the counter-example is Silo). The marker is kept until every acknowledgement. Items are reserved. One transaction at a time per profile. | A failure and a concurrent writer at every step; two trades of the same sword. |
| T3 | Games with gifts, presents or offline admin actions | Delivered exactly once. | An inbox. A quota per inbox and per sender. A sweeper for pending outgoing entries. | Scenarios: replayed delivery; source crashed after the debit; flooded inbox. |
| T4 | Games whose world is saved in other keys (private worlds, for example) | A deposit into a world key does not duplicate. | Through the inbox (T3) when possible, otherwise T2. The lease of a world key follows P1 to P3. | Same as T2 and T3. |
| T5 | Any game that sells products | A purchase is never lost and never granted twice. | The purchase id and the grant go in the same write. `PurchaseGranted` is returned after `Saved`, otherwise `NotProcessedYet`. The shop is closed during a freeze. A purchase for someone else or outside the profile becomes a pending delivery, then T3. | Scenarios: replayed receipt; failed save; grant impossible, so the answer is `NotProcessedYet`; shutdown during the purchase. |
| T6 | Refunds: any game that sells. Orphans: games with trades | Nothing stays hanging. | A refund webhook leads to a withdrawal operation. An abort timeout and a sweep clear orphan transactions. | Scenarios: refund; orphan transaction. |

## 5. Integrity and detection

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| I1 | Games with unique tradable items | Every unique item has an identity and a provenance. | A unique identifier that is never reused, and the operation that created it. Counters (coins, resources) do not need one. | Invariant: an identifier is in one container only. |
| I2 | Large economy | Currency and items can be checked. | The deltas of operations are sent in batches to an external collector, and gaps are tolerated. For a modest game, the economy events of `AnalyticsService` (A4) are enough. | Conservation audit on the bench. |
| I3 | Large economy | A wave of duplication shows in less than a day. | Checks of totals outside the game servers, relative thresholds, an alert. | Scenario: a bug that creates value. |
| I4 | All | Corrupt data neither spreads nor is erased. | The original bytes are kept in quarantine. By default the player is sent away, and a slice holding value is never reset to its default. A circuit breaker stops loads above a failure rate, because then the code is what is wrong. | Scenarios: corrupt slice; `validate` broken for everyone. |
| I5 | Games with transfers | An investigation is possible several days later. | Every write carries the build and the server. The operation log is kept at least as long as the detection delay. | Exercise: a wave found three days after it started. |

## 6. Schema and deployments

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| S1 | All | Every feature declares its part. | All slices of a player are in one key. Unknown slices are kept. | Generation check. |
| S2 | All, from release | A failed migration breaks nothing. | Migrations are per slice and run on a copy, which is adopted only if everything succeeds. Otherwise the player is sent away and an alert fires. | Scenario: failing migration. |
| S3 | All, from release | A deployment can be rolled back. | Two steps: first a build that can read the new shape, then activation. The copy from before the migration is kept N days. An old server refuses a record only if a migration ran on it, and it checks this **before taking the lock**: the record lists its named migrations, and a server that does not know one of them refuses without writing anything (an idea from DataStack). | Scenarios: rollback after 10 % migrated; places published separately. |
| S4 | All | The format stays readable by our tools. | No dense custom encoding in version 1. Every codec has its Lune decoder. | Round trip of every codec. |

## 7. Operations and repair (for release)

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| X1 | Base for all. Channels with transfers | Features can be switched off live. | Base: the shop, and a global read-only switch. With transfers: trades, gifts, chests. The switches live in a global store, are closed by default when it cannot be read, and have a measured delay before they take effect. | Scenario: switch turned off during a trade. |
| X2 | All | A restore neither recreates nor loses anything. | The nearest hourly version is merged with the current state (receipts, markers, incremented epoch). A restore never brings back an erased player, and it refuses a live lock or a pending transaction. | Restore exercise. |
| X3 | All | We are told when something is wrong. | Aggregated counters sent every minute to an external collector, a heartbeat, relative thresholds, and a procedure per alert. | An alert triggered during the real-server trial. |
| X4 | All | Support acts without conflict. | Lune tools over Open Cloud: read, decode, freeze, and leave an order in the key. Their request rate is limited. | Support exercise. |
| X5 | All (simple form). Extended if ids appear elsewhere | Right to erasure (GDPR). | An erasure webhook. An "erased" marker that is stronger than the lock. Deletion of the key, with a proof returned. The versions of a deleted key still live for 30 days. If the game keeps the id in other keys (trades, leaderboards, worlds): extended erasure, or a pseudonym. | Erasure scenario with the player connected. |
| X6 | Nobody in version 1 | Data older than 30 days. | The latest version never expires. Weekly copies only if a game needs them later. | Decision reviewed at release. |

## 8. Proofs and adoption

- **A deterministic simulation bench in Lune**, starting from KeepBlox's. It has a fake DataStore with conflicts, throttling, a full queue and writes that succeed but report an error. Each server has its own clock, with drift. Servers freeze and wake up. Players change server. Invariants are checked on the whole history. The scenarios of a module only run when the module is turned on.
- **DataStore conformance specs**, shared by the fake and the real service: conflicts and the transform run again, `nil` that cancels, error codes, the hourly version, `UpdatedTime`, rate limits. They run on the fake in Lune and on the **real DataStore through jest and Open Cloud Luau Execution**, in a CI place. A difference proves that the simulation lies.
- **Integration tests on the real DataStore** by the same route, before the trial with players. Several Open Cloud tasks in parallel play several servers. They use a dedicated test experience and stores named per run (N3). The Open Cloud key lives only in the CI secrets or on the maintainer's main machine, never on a machine that runs long trials.
- **Mutation testing.** The suite must detect every mutation of the code.
- **A TLA+ specification** of the session handover and of the transaction.
- **A trial on real servers** before any adoption. A simulated bench only tests its own simulations.
- **Parameters measured by the bench** before version 1: lease duration, margin, renewal period, save interval, wait on join, maximum accepted loss, per-player limits, maximum sizes.
- **Gradual adoption.** The owner's games move one at a time, behind a facade that keeps their existing call sites, starting with the features that handle currency and purchases. A game's previous library stays as a fallback only if it can still read the format.

## 9. Player identity and store naming (core)

**Context.** Roblox is introducing Scoped User Identifiers ([announcement](https://devforum.roblox.com/t/update-on-safety-privacy-introducing-scoped-user-identifiers/4677155), 2026-06-10, updated 2026-09-01). New players receive an id that is specific to each experience. Existing players keep their global id. DataStores keyed by `UserId` keep working. What breaks is anything that assumes an id means the same player from one game to another. To be checked again against the documentation before the code is written.

| Id | Guarantee | Means | Test |
|---|---|---|---|
| N1 | A player's id is used in one place only. | One function builds a player's key, and it has an inverse. | Round trip, with a global id and with a scoped id. |
| N2 | No data assumes an id is valid from one game to another. | Links between games go through an account identifier of our own, or through Account Linking. Nothing of value is carried in `TeleportData`. | Scenario: player with a scoped id. |
| N3 | The store name and the key are decided from the context, in one place. | A naming function (environment, data version, Studio, place, player, tester, test run) with its inverse. Studio never touches production. | A table of contexts; Studio refused on production. |
| N4 | A fresh profile or an isolated tester needs no code change. | Overrides through configuration. | Scenario: isolated tester. |
| N5 | Changing a name loses nothing silently. | Before release, a reset that is a stated decision. After release, a migration. An unknown name is reported. | Scenario: name version changed. |

## 10. What no Roblox library can guarantee

These are to be detected and repaired, not promised:

- a frozen server that changes, in memory, a state that no key fences;
- the intermediate states visible during a transaction between keys;
- the outcome of a write whose error is ambiguous, until the next read;
- up to one hour of history per key (hourly versions), and everything older than 30 days unless we keep our own copies;
- duplications born from a bug in the game's logic, which only the audit and the switches catch.

## Credits

The library was designed after reading other libraries and the literature on distributed systems. What follows credits ideas. No code from these projects is in this repository unless [`THIRD-PARTY.md`](../THIRD-PARTY.md) says so.

### Roblox libraries

| Library | Author, license | Idea taken |
|---|---|---|
| [ProfileStore](https://github.com/MadStudioRoblox/ProfileStore) | MadStudio, Apache-2.0 | The session lock stored in the record itself, and the purchase id kept in the profile so a receipt is granted only once it is saved (P1, T5). It is also the baseline the bench runs first. |
| [Scribe](https://github.com/ericplane/Scribe) | ericplane, MIT (its patches to ProfileStore under Apache-2.0) | A save that says what happened to it, `Saved`, `NotOwned` or `Failed`, instead of a silent success (E1), receipts granted only after a durable write (T5), and the outbox for gifts (T1). |
| [KeepBlox](https://github.com/XopoIII/KeepBlox) | XopoIII, MIT | The fault-injection bench: fake services, an invariant registry, ProfileStore as a reference and mutation testing (section 8). Also fencing by a session counter plus a lease counter, and the takeover as a conditional write on what was observed (P1, P3). |
| [DataForge](https://github.com/PepeElToro41/dataforge) | PepeElToro41, MIT | The two-phase protocol for a transaction across several keys, decided by one conditional write and resolved by the next reader (T2). |
| [Ledger](https://github.com/XoifaiI/Ledger) | XoifaiI, MIT | Named, idempotent operations whose outcome is kept in the value (A4, E2), an observable unresolved state (A6), and the use of TLA+ for the protocol (section 8). |
| [DataKeep](https://github.com/noahrepublic/DataKeep) | noahrepublic, MIT | The release request written in the key itself, which removes the dependency on MessagingService (P4). |
| [Branch](https://github.com/PraxPrix-Studios/Branch-Framework) | PraxPrix-Studios, MIT | Migrations that run on a copy adopted only if all of them succeed, with a stored version number that never goes down (S2, S3). |
| DataStack (Wally package `itzbbbbas/datastack`, no public repository) | itzbbbbas, MIT, a fork of DataForge | The refusal before the lock: the acquisition checks that this server knows every named migration of the record before it writes anything (S3). The shape of fault injection shipped to games, `failNext(..., "before" \| "after")` (A8). A restore that refuses a live lock or a pending transaction (X2). |
| [Geode](https://github.com/qvyra/geode) | qvyra, MIT | `lastSession = { session, revision }` kept in the record, which resolves an unknown outcome at the next read (E1). Contract suites run on the fake services and on the real ones through Open Cloud (section 8). Its observations of the real service, to verify (section 0). |
| [server-sync](https://github.com/dooougs/server-sync) | dooougs, MIT | For the future `shared` mode (P6): the version guard inside the transform itself, and the idempotent merge as the answer to unknown outcomes for data with no value. Its wall-clock ordering is the part not to take. |
| [Nevermore's DataStore](https://github.com/Quenty/NevermoreEngine) (`src/datastore`) | Quenty, MIT | The shutdown lessons: `BindToClose` waits for the releases in flight, and a save never cancels a shutdown in progress (E4, P4). Its soft session lock also gave the scenario "stolen, released, then written by the former holder" (P1). |
| [Silo](https://github.com/ratplier/silo) | ratplier, MIT | A counter-example, credited for what it shows must not be done: lifting the lock of an undecided transaction without first writing the abort lets the transaction apply on one side only, with no failure at all. Hence the rule in T2 and the concurrent writer at every step of its test. |
| Suphi's DataStore Module | 5uphi, 0BSD | The lease: the holder stops by itself before the lock expires, measuring with `os.clock` (P2). |
| [DataStore2](https://github.com/Kampfkarren/Roblox) | Kampfkarren, custom license | Ideas only, never code, because its license forbids reuse on our terms. All slices of a player combined in one record (S1), a codec per slice (A2), and validation before a write. |
| uright | Kampfkarren, unpublished | Ideas only, from the author's public descriptions. The shape of a slice declaration (`key`, `default`, `validate`, a codec), one record per player, pure commits (A2, A4), and the warning that a bench made of mocks tests its mocks, hence the real-server trial (section 8). |

### Literature

| Source | What it informed |
|---|---|
| Kleppmann, [How to do distributed locking](https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html) (fencing tokens) | A lease holder can freeze anywhere, so the storage must refuse stale writers. The epoch checked inside `UpdateAsync` is that fencing token (P1). |
| Google, [The Chubby lock service](https://storage.googleapis.com/gweb-research2023-media/pubtools/4444.pdf) | The lock generation checked by the resource, and the delay before a lost lock can be taken again. The taker waits for the lease plus a margin on its own clock (P3). |
| Google, [Percolator](https://www.usenix.org/legacy/event/osdi10/tech/full_papers/Peng.pdf) | The decision of a transaction lives in one primary key, and any server that meets an abandoned transaction can finish it (T2). |
| Stripe, [idempotency keys](https://stripe.com/blog/idempotency) | A write can succeed and still return an error, so the operation identifier lives in the data and a retry sees it was applied (E2). |
| The [transactional outbox](https://microservices.io/patterns/data/transactional-outbox.html) pattern | The debit and the pending outgoing entry go in the same write, delivery is at least once, and the receiver is idempotent (T1, T3). |
| FoundationDB, [simulation and testing](https://apple.github.io/foundationdb/testing.html) | Deterministic simulation: the whole system runs in one thread with injected faults and a fixed seed, so every failure replays identically (section 8). |
