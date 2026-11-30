# Requirements

What the library must guarantee, prevent, detect and repair, for every game that uses it.

Each requirement states a guarantee, the means that keeps it, the test that proves it, and **for whom** it applies. A simple game must get a simple library: the heavy protections switch on only where a game needs them. Nothing counts as done until its test exists.

**Revision:** version 6, 2026-11-30 (buffers, the codecs of Roblox datatypes, the compact form and the freeze measured in [`values.md`](values.md)). What changed in each version is in the [changelog](#changelog).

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
- [Changelog](#changelog)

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
| Revision | A number each session gives to each of its writes, one more every time. The key keeps the last one written, so a late copy of an older write is recognised and cancelled. |
| Lease | The owner's local right to let value leave the record. It has an expiry measured on the owner's own clock and is extended by each confirmed write of the session. |
| Holder | The server that owns a record at the moment another server wants it. |
| Taker | The server that asks for a record held by another server. |
| Third-party zones | The parts of a record that servers other than the owner may write: the inbox, transaction entries, the release request and support orders. The owner's save merges them. |
| Freeze of value | The state of a record whose lease expired or is not earned yet, whose save failed or has an unknown outcome, or whose release is under way. Operations that move value out and the shop are refused. The player keeps playing. |
| Fresh read | A read that asks the service and not the server's read cache (section 0). |

## Core and modules

One fact bounds everything else: **the player never writes their own data**. Every write goes through a server. The risks therefore come from three sources only:

1. outages, and servers that crash or freeze;
2. what the game lets pass from one player or key to another;
3. bugs in the game itself.

| Block | For whom | Requirements |
|---|---|---|
| **Core** | Every game | A1 to A9, P1 to P5, P7, E1 to E5, I4, S1, S4, N1 to N5, X5 (simple form) |
| **Robux purchases** | Any game that sells developer products (nearly all) | T5, T6 (refunds) |
| **Transfers**: trades, gifts, dropped items, deposits into another key | Only games where value passes from one player or key to another. In version 1 a trade needs its records held by one server (T2); between servers, value goes through the inbox | T1 to T4, T6 (orphans), E6 (per-player limit), I1, I5, X1 (channels) |
| **Player content** | Games that save free text, unbounded lists or builds | E7 |
| **Shared data** between servers | Custom leaderboards, global counters, guilds | `shared` mode (P6), not in version 1 |
| **Large economy** | Games with many players and many trades | I2, I3 |
| **Operations** | Any game in production. To set up for release, not before | S2, S3, X1 (base), X2, X3, X4 |

Before a game is released, the rule is: no migration, outdated data is wiped. S2 and S3 only make sense from release onwards.

## 0. Platform constraints

Checked against the official documentation on 2026-11-30: [error codes and limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits), [versioning, listing and caching](https://create.roblox.com/docs/cloud-services/data-stores/versioning-listing-and-caching). What the documentation does not settle was measured on the real service by the first two runs of the conformance suite (section 8), and is in the table further down.

- **Atomicity.** `UpdateAsync` is atomic on **one key only**. Its transform function is run again on a conflict, and returning `nil` cancels the write. An error can be returned although the write happened.
- **Budgets are per experience and shared with Open Cloud.** Reads: 300 + 40 × connected players per minute. Writes: 300 + 20 × connected players per minute. `UpdateAsync` counts as a read **and** a write. Per-server limits apply on top, with a queue of 30 requests, after which requests fail. Throughput per key: 4 MB per minute for writes, as documented; the real service has not shown that limit yet (table below).
- **Size and storage.** 4 MB per key. The latest versions of all keys are limited to 500 MB + 1 MB × players who ever played, with no expiry.
- **Versions.** One per key and **per UTC hour** (the first write of the hour). A version expires 30 days after it was overwritten. The latest version never expires.
- **Other services.** MemoryStore is not durable and has had real outages (2023 to 2025). MessagingService delivers at most once.
- **Clocks.** `os.time` differs from one server to another. `os.clock` only measures local durations. `UpdatedTime` is the clock of the DataStore service.
- **Servers.** They crash, they freeze, and they lose one service but not the others. `BindToClose` gives 30 seconds. The places of a universe are published separately. `TeleportData` comes from the client.

**Measured on the real service.** Run 1 was one server with no player, for 44 seconds. Run 2 added the commit after a stale read. The conformance suite makes every measurement below again at each of its runs on the real service, and the fake DataStore follows them, so a change of the service would show. A figure read from the request budgets is approximate: they refill while a call runs.

| Fact | Measured by |
|---|---|
| **Read cache.** A server that read a key is served that value again for a few seconds, by `GetAsync` and by the first run of an `UpdateAsync` transform alike. Two seconds after a read, a transform was given 4 while the key held 5; `GetAsync` without the cache returned 5. Geode had observed the same, with a window of about 4 seconds. | Run 1, `updateReadsCache` |
| **A commit after a stale read is atomic.** The transform first saw the cached value, was run again on the current one, and that result was committed. `UpdateAsync` stays a compare-and-set behind a stale cache: the cache can mislead a transform that cancels, never one that commits (P7). | Run 2, `staleCacheCommit`, 3 of 3 rounds |
| **Call costs.** A committing `UpdateAsync` draws one request from the `UpdateAsync` budget and one from the `SetIncrementAsync` budget, and nothing from the `GetAsync` budget. A transform that is run again costs nothing more. A cancelled `UpdateAsync`, whose transform returns `nil` or throws, sends no request and draws nothing; a transform that throws does not make the call raise. | Run 1, `callCosts` and `rerunCost` |
| **Startup budget.** A server with no player starts with 120 requests of each type, refilled by 60 a minute. A budget was seen at 146, so it holds more than its start. | Run 1, `startupBudgets` and `budgetRefill` |
| **Versions.** `keyInfo.Version` changes at every write, while `ListVersionsAsync` keeps one version per UTC hour: it listed one version after three writes in the same hour. | Run 1, `versionPerWrite` |
| **Key info.** A transform that returns the value alone, without the user ids and the metadata, clears them. | Run 1, kept as the case `updateClearsUserIdsAndMetadata` |
| **Throughput per key: unconfirmed.** Three writes of 1.6 MB to one key within a few seconds, 4.8 MB against the documented 4 MB per minute, were all accepted, and again three writes of 1,600,000 bytes in run gh-46513061746-1. Nothing may rely on that limit until a run finds where it bites. | Run 1 and run gh-46513061746-1, `keyThroughput` |
| **Buffers in JSON.** A data store value goes through `HttpService:JSONEncode`, which writes a buffer as `{"m":null,"t":"buffer","base64":"..."}`, or `{"m":null,"t":"buffer","zbase64":"..."}` holding a zstd frame in base64. The frame is exactly `EncodingService:CompressBuffer` at **level 1** (every buffer compressed, 1 KB to 3 MB, four contents), with no checksum; it declares its size, as a single segment up to 512 KiB and after a window descriptor above. `zbase64` is chosen when the frame is **at least 2 bytes shorter** than the bytes: this rule alone gives the form of every size from 0 to 200 bytes of four contents (804 forms; comparing base64 or JSON lengths misses 6). The library measures a size with `JSONEncode` itself, through the services; the bench emulates it and gives every measured length exactly, but one (100 KB of packed records, 0.3% short, [`values.md`](values.md)). | Run gh-46513061746-1, `storesBuffers` |
| **The size limit is on the `JSONEncode` length, and strict.** A value whose JSON is 4,194,303 bytes is accepted, one of 4,194,304 refused (`105: Serialized value exceeds 4MB limit.`), and 6 MiB of zeros, whose JSON is 320 bytes, accepted: what counts is the compressed form, not the raw bytes. The fake refuses at the same length. (Run gh-46508905542-1 had a buffer of 3,145,704 bytes accepted that the fake of the time counted 3 bytes over; it counted the base64 form wrongly.) | Run gh-46513061746-1, `storesBuffers` |
| **Strings that are not UTF-8 are refused, never altered.** For each invalid kind (a lone continuation byte, truncated 2-byte and 3-byte sequences, overlong forms in 2 and 3 bytes, the encoded surrogates `D800` and `DFFF`, a code point above U+10FFFF, a 5-byte form, the byte `FF`), the engine's `utf8.len` returns nil, `JSONEncode` raises `Can't convert to JSON`, and `SetAsync` and `UpdateAsync` both raise `104: Cannot store string in data store. Data stores can only accept valid UTF-8 characters.`; nothing is stored, altered or not. Lune 0.10.4 refuses the same set in `utf8.len` and in its JSON encoder. A NUL byte inside a string is valid: `utf8.len` counts it, `JSONEncode` writes `\u0000`, and both writes read it back the same. An e acute and an emoji are written raw, not escaped, and read back the same. `isStorable` relies on `utf8.len`, so it refuses at the edit what the service would refuse at the save. | Run gh-46517916898-1, `refusesInvalidUtf8` (11 cases passed, 5 skipped) |
| **How `JSONEncode` escapes a string.** A quote is written `\"` and a backslash `\\` (4 bytes for the string of one character), a newline `\n` and a tab `\t` (4), the byte `01` as `\u0001` (8), and a slash is not escaped (3). These are the lengths `estimateBytes` counts with no encoder and the fake's encoder writes; the case checks each text at every run. | Run gh-46517916898-1, `refusesInvalidUtf8` |

**Still open**, to measure on the real service:

- whether a request over the experience budget fails or waits, and the per-server rates with players and under load;
- where the throughput limit of a key bites, and whether a write over it fails or waits;
- the exact length of the cache window, whether a server's own writes refresh it, and whether a missing key is cached;
- the new version at the UTC hour itself, which needs a run started just before one;
- whether `UpdatedTime` of successive writes of one key never goes back (before the age credit of P3 is turned on);
- whether MessagingService delivers to a server that resumes after a freeze, and which local clocks advance across a real freeze.
- how `JSONEncode` writes the byte `7F`, a carriage return, a backspace and a form feed (noted by `refusesInvalidUtf8`, not yet reported), and how it writes numbers: `estimateBytes` counts at least what the fake's encoder writes (1e17 as `100000000000000000`, -0 as `-0.0`), which may differ from Roblox's.

## 1. What the developer sees (core)

Five notions for daily use: **slice**, **read**, **update**, **operation**, **observe**.

| Id | Requirement |
|---|---|
| A1 | **Synchronous in memory.** Reading, updating and running an operation on a profile never yield. Two calls with no wait between them go out in the same save. A change that touches several slices of one player (`applyAll`) is synchronous too, and all or nothing. Only loads, releases, transactions between keys, receipts and forced saves are asynchronous. |
| A2 | **A slice fits in a few lines.** `key` and `default` are required. `studio`, `validate` (derived from the default when missing), `totals`, `uniques` (I1), `maxBytes` (E7), `refuseBuffers` (E7), `migrations` (each with an optional way back, S3) and `codec` are optional. Filling in missing fields from the template and keeping unknown slices are automatic. |
| A3 | **The machine recognises value leaving.** A write that lowers a declared total (`totals`) or that touches another key is an operation. A plain update that would do so is refused in Studio and in tests. In production it is applied, counted and reported: refusing it there would turn a missed test into a broken game. A game with no `totals` has nothing to do. |
| A4 | **Named operations.** An operation is a pure function `(data, arguments) -> (new data or nil, result)` with a source, a destination and amounts. Operations feed analytics and leaderboards and, when the game has transfers, idempotency and audit. |
| A5 | **Signals.** Loaded, about to save, saved with its outcome, an unknown outcome resolved (E1), session lost, released, and the freeze of value starting or ending (A9). `changed` per slice, fired once per write, with the previous value and the name of the operation. A warning in Studio above a few writes per second. |
| A6 | **Readable results.** `{ ok, value }` or `{ ok = false, reason }`. A `pending` state can be observed, for asynchronous operations only. It settles as done, as failed, or as `unresolved` when the keys cannot say yet: a transaction reports what its participants hold (T2). |
| A7 | **Strict Luau** with no `:: any` in game code. A slice is referred to by its typed handle. |
| A8 | **Loadable outside Roblox.** Services are injected, types live apart, and a synchronous simulated mode injects failures on demand. The failure injection ships to games so they can test their own operations (`failNext(..., "before" \| "after")`, an idea from DataStack). |
| A9 | **The freeze is visible.** The game can ask at any moment whether value may leave a profile, and is told when the answer changes, so the interface greys out a shop or a trade instead of failing a click. |

## 2. Ownership of a record (core)

| Id | Guarantee | Means | Test |
|---|---|---|---|
| P1 | Two servers never both write the owned data of the same record. | Owner, epoch and renewal counter are stored in the key. Every write of a record is an `UpdateAsync` that cancels if the owner or the epoch changed. `SetAsync` is never used on a record; the one exception is derived data outside records that the next save repairs (leaderboard entries). The epoch never goes down: it stays in the key when the record is released, and **an absent lock is not one's own lock** (a flaw seen in Nevermore's DataStore: after a steal and then a release, the former holder wrote stale data again). The third-party zones (inbox, transactions, release request, support orders) may be written by others and are merged by the owner's save. A game with no transfers only has the release request. | Invariant: no write by a non-owner outside the third-party zones. Scenario: stolen, released, then written by the former holder. |
| P2 | A server that lost ownership, or whose save fails, no longer lets value leave. | A local lease, counted from a time read before the renewal is sent and kept only if that write is confirmed. The time elapsed is the larger of two local durations (`os.clock` and `os.time`), so a clock that stops during a freeze does not hide the gap. An expired lease, a failed save or an unknown outcome freezes value: operations that move value out and the shop are refused, and the player keeps playing. Value is frozen too once a release is under way (P4), and **a session acquired because an earlier attempt had landed has no lease until its first `Saved`**: counted from the retry, its lease could outlive the taker's wait (found by the model checker). **In a game with no transfers the freeze has no visible effect**: a stale server can only lose its own progress, because P1 refuses its writes. | Scenarios: frozen server; failed save followed by a transfer; acquisition that landed but was reported as an error, then a takeover. |
| P3 | A taker never takes over from a live holder. | The takeover is conditional on a renewal counter that stayed unchanged for the lease duration plus a margin, measured on the taker's own clock from the moment its observation returned, with the smaller of two local durations. Ownership is never stolen on a date compared between servers. One shortcut is allowed: the time between two `UpdatedTime` stamps of the same key, both set by the service and never compared with a server's clock, may count towards the wait, so that a record left by a crashed server does not cost every later load the full wait. It stays off until the real service is shown to stamp the writes of a key consistently (section 0). | Scenarios: skewed clocks; failing renewal; a clock that stops during a freeze; with the shortcut on, a holder that crashed long ago and one that is alive. |
| P4 | A player who changes server finds everything. | The taker writes a release request in the key, which names the session and the epoch it targets. The holder's next write reports the request and does not obey it: the holder first stops letting value out, then saves and releases in one write (a write that released by itself left the former holder serving value from a record with no owner, found by the model checker). The arriving server waits, with a bound longer than the 30 seconds of `BindToClose`, then takes over under P3; past a longer bound the load gives up (P5). On the same server, a new load waits for the release already in flight. A release names the session it ends, so the handler of an old visit cannot release a new one. **No state is indexed by the `Player` instance**, always by the id (N1). | Scenarios: server change; quick return with the old `Player` still referenced; game update; release written but reported as an error; request read by a renewal while the taker waits. |
| P5 | A service outage neither kicks the players already in a session nor loses data. | DataStore outage: freeze (P2) with no kick, and recovery with jitter when the service returns. A load that cannot finish within its bound gives up: the arriving player, who has no session yet, is sent away with a message, and nothing was written but a release request (E5). Neither MemoryStore nor MessagingService is used in version 1. | Scenarios: DataStore down for 5 minutes; for 1 hour; a load that cannot finish. |
| P6 | The ownership mode can be replaced later. | Version 1 has `session` only. The mode is an isolated component, so that `shared` (shared data) and then `native` (if Roblox ships a lock) can be added. The future `shared` mode splits in two: **convergent** data with no owner (idempotent merge, guarded by a version inside the transform) and data **of value** under a lease. Ordering is never based on the wall clock (lessons from server-sync). | Every scenario is run again for each new mode. |
| P7 | A value served by the read cache never ends a session, refuses a load or shortens a takeover. | The first run of a transform may be given a cached value (section 0). A commit is safe, because the service runs the transform again on the current value. A cancel is only an opinion about the cache, so a cancel that ends something (a session lost, a load refused, a delivery counted as already applied) is confirmed on a fresh read first. A waiting load polls with fresh reads. What a takeover relies on comes from one value. A confirmed write that is later missing from the key stays detectable, and is counted. A fresh read before every write that may commit exists as an option, off since run 2. | Scenarios against a stale cache in the fake: a save sent just after an older read; a holder that released while a taker polls. On the real service, the `staleCacheCommit` measurement of the conformance suite: a `stale` round would reopen this requirement. |

## 3. Writes and saves

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| E1 | All | A save says what it did. | Four outcomes: `Saved`, `NotOwned`, `Failed`, `Unknown`. `Failed` means the write cannot have landed, by a table of error codes: a refusal made before the request left, or a value the service refuses. Anything else, and a call with no answer, is `Unknown`. `Unknown` counts as a failure for the freeze until the next read. The record keeps `lastSession = { session, revision }`, so the next read recognises the server's own past write despite the error (an idea from Geode). | Invariant: declared saved means present in the key. |
| E2 | All (simple form). Reinforced with transfers | A retry never applies twice, and a late copy of an old write changes nothing. | The writes of a profile are complete states, so replaying one has no effect. Each carries a revision, and a write whose revision is not above the stored one is cancelled: a copy of an old save that lands late cannot put older data back, nor an old renewal a counter a taker already observed (the stamp of KeepBlox; the model fails without it). With transfers: an identifier per operation, and a sequence number per pair of source and target for deliveries, sent strictly in order (T3). | Scenarios: written but reported as an error; an old save that lands after a newer one. With transfers: late redelivery. |
| E3 | All | Every profile is saved regularly. | A deadline per profile, and a scheduled retry after a failure. The periodic save and the renewal of the lease (P2) are one write: one period and one budget, a profile with nothing changed still writes, and the most a crash loses is one renewal period. | Scenarios: mass departures; repeated failures; crash, with the loss bounded by the period. |
| E4 | All | Shutdown saves everything that can be saved. | New operations stop, and saves run in parallel inside `BindToClose`, which also waits for the releases already in flight. A save never cancels a shutdown in progress (lessons from Nevermore's DataStore). | Scenario: 50 players, slow DataStore. |
| E5 | All | A failed load destroys nothing. | The player is sent away with a message. A template is never saved over existing data. | Scenario: failed read. |
| E6 | Mostly games with transfers, shared data or large profiles | Nobody empties everyone's budget. | By construction an ordinary action costs no request (A1). Only actions that write at once (trade, gift, deposit, forced save) have a per-player limit. Under pressure, releases and receipts go first. | Scenarios: spam of an ordinary action costs zero requests; spam of trades is limited. |
| E7 | Games that save content coming from the player | A record does not grow until it breaks. | A maximum size per slice (`maxBytes`, with a default), checked when the slice is modified, on the size Roblox computes: the length of the value through `HttpService:JSONEncode`, taken from the services (a buffer is written in base64, or compressed by zstd and then in base64, section 0). Buffers are storable unless the slice refuses them (`refuseBuffers`), and every copy of a value copies its buffers. A live value never holds a buffer, which cannot be frozen: the edit is refused, a load is refused as `Corrupt` after the migrations, and binary data lives in a string stored as a buffer by a codec (`codecs.bytes`). The arguments of a transfer or a dropped item that hold a buffer are refused before the debit, since the credit on the target would refuse them after it: binary data travels there encoded as text. A string that is not UTF-8 is refused at the edit, never at the save, so a failed save cannot leave one side of a transfer saved. Player text is sanitised before it is stored. An alert on the average size per player. | Scenarios: unbounded text or list; string refused by DataStore. Conformance: a buffer kept byte for byte, how JSONEncode writes it, and the writes refused around the limit; what the engine does with a string that is not UTF-8. Specs: a buffer refused in a live value at the edit and at the load, and in the arguments of a transfer or a drop; a value that contains itself refused as `Invalid`; numbers never estimated shorter than the encoder writes them; every length the real run measured, against the emulation. |

## 4. Movements of value

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| T1 | Games with gifts, dropped items another player can pick up, or trades | The debit is durable before the credit is, including on a single server. | Every transfer is an operation: the debit and a pending outgoing entry go in the same write of the source, and the credit follows and is idempotent. A dropped item stays in the dropper's record, marked as on the ground, until someone picks it up, and the pick-up is a transfer from the dropper to the picker. The item thus belongs to a key at every instant, never to memory alone, and goes back to its owner if nobody takes it. | Scenarios: A gives to B, B leaves and is saved, A's server crashes; item dropped, then the dropper's server crashes. |
| T2 | Games with trades. In version 1, between records held by the same server | A trade is all or nothing. | DataForge's protocol with Ledger's named operations. **In version 1 every participant is a record the coordinating server holds, with its value free to leave**: a trade between two players on one server, or with a world record that server holds. Value that must cross servers goes through the inbox (T1, T3), and the record format leaves room to lift the limit. An abort is written in the decision key, and **whoever lifts the lock of an undecided transaction writes the abort first** (the counter-example is Silo). The marker is kept until every acknowledgement. A record remembers the outcome of its last transactions and refuses a prepare for one it already resolved, so a late copy cannot apply a second time. The result is reported from what the participants hold, never from the decision key, and is `unresolved` while they cannot say (A6). The slices a transaction touches are reserved until the decision, about a second: coarser than a reservation per item, and simpler to prove. One transaction at a time per profile. | A failure and a concurrent writer at every step; two trades of the same sword; a prepare that lands after the outcome; a coordinator frozen between its prepares and its decision. |
| T3 | Games with gifts, presents or offline admin actions | Delivered exactly once. | An inbox. A quota per inbox and per sender. The deposits of a pair go strictly in sequence: an entry is sent only once every earlier one is confirmed delivered, by the owner and by a sweeping tool alike (sent ahead, it makes the earlier entry count as already applied, and its value is lost; found by the model checker). A credit that cannot be applied is parked: it blocks nothing and loses nothing, and support can apply it by an order (X4). Pending outgoing entries are delivered by the source's owner, at the next load of the source, or by a tool given a list of keys. **No sweeper runs unattended in version 1**: finding such records without a list costs an index write per transfer, and the bench measures how long entries wait before that price is paid. | Scenarios: replayed delivery; source crashed after the debit; flooded inbox; deposit sent out of order; credit that cannot be applied. |
| T4 | Games whose world is saved in other keys (private worlds, for example) | A deposit into a world key does not duplicate. | Through the inbox (T3) when possible, otherwise T2. The lease of a world key follows P1 to P3. A record no server holds for long (a shared chest) collects entries in its inbox and is compacted by a short session: acquire, apply the inbox, release. | Same as T2 and T3. |
| T5 | Any game that sells products | A purchase is never lost and never granted twice. | The purchase id and the grant go in the same write. `PurchaseGranted` is returned after `Saved`, otherwise `NotProcessedYet`. The shop is closed during a freeze. A purchase for someone else or outside the profile becomes a pending delivery, then T3. | Scenarios: replayed receipt; failed save; grant impossible, so the answer is `NotProcessedYet`; shutdown during the purchase. |
| T6 | Refunds: any game that sells. Orphans: games with trades | Nothing stays hanging. | A refund webhook leads to a withdrawal operation. An abort timeout and a sweep clear orphan transactions. The sweep resolves each participant through a short session, by the normal load, and leaves a record held by a live server to that server. | Scenarios: refund; orphan transaction. |

## 5. Integrity and detection

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| I1 | Games with unique tradable items | Every unique item has an identity and a provenance. | A unique identifier that is never reused, declared by the slice (`uniques`), and the operation that created it. Counters (coins, resources) do not need one. | Invariant: an identifier is in one container only. |
| I2 | Large economy | Currency and items can be checked. | The deltas of operations are sent in batches to an external collector, and gaps are tolerated. For a modest game, the economy events of `AnalyticsService` (A4) are enough. | Conservation audit on the bench. |
| I3 | Large economy | A wave of duplication shows in less than a day. | Checks of totals outside the game servers, relative thresholds, an alert. | Scenario: a bug that creates value. |
| I4 | All | Corrupt data neither spreads nor is erased. | The original bytes are kept in quarantine. By default the player is sent away, and a slice holding value is never reset to its default. A circuit breaker stops loads above a failure rate, because then the code is what is wrong. | Scenarios: corrupt slice; `validate` broken for everyone. |
| I5 | Games with transfers | An investigation is possible several days later. | Every write carries the build and the server. The operation log is kept at least as long as the detection delay. | Exercise: a wave found three days after it started. |

## 6. Schema and deployments

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| S1 | All | Every feature declares its part. | All slices of a player are in one key. Unknown slices are kept. | Generation check. |
| S2 | All, from release | A failed migration breaks nothing. | Migrations are per slice and run on a copy, which is adopted only if everything succeeds. Otherwise the player is sent away and an alert fires. | Scenario: failing migration. |
| S3 | All, from release | A deployment can be rolled back. | Two steps: first a build that can read the new shape, then activation. A migration that takes the two steps declares its way back: until activation, saves keep writing the old shape, which the previous build still reads. A migration with no way back applies at once, the form for a game before release. The copy from before the migration is kept N days. An old server refuses a record only if a migration ran on it, and it checks this **before taking the lock**: the record lists its named migrations, and a server that does not know one of them refuses without writing anything (an idea from DataStack). | Scenarios: rollback after 10 % migrated; places published separately. |
| S4 | All | The format stays readable by our tools. | Plain JSON by default. A codec is pure Luau, so the same file is its Lune decoder; the codecs of Roblox datatypes store short arrays of numbers or names. The compact codec (a slice packed into one buffer) is opt-in and versioned, for a slice measured to gain from it ([`values.md`](values.md)). | Round trip of every codec; a corrupt compact buffer refused. |

## 7. Operations and repair (for release)

| Id | For whom | Guarantee | Means | Test |
|---|---|---|---|---|
| X1 | Base for all. Channels with transfers | Features can be switched off live. | Base: the shop, and a global read-only switch. With transfers: trades, gifts, chests. The switches live in a global store, are closed by default when it cannot be read, and have a measured delay before they take effect. | Scenario: switch turned off during a trade. |
| X2 | All | A restore neither recreates nor loses anything. | The nearest hourly version is merged with the current state (receipts, markers, incremented epoch). A restore never brings back an erased player, and it refuses a live lock or a pending transaction. | Restore exercise. |
| X3 | All | We are told when something is wrong. | Aggregated counters sent every minute to an external collector, a heartbeat, relative thresholds, and a procedure per alert. | An alert triggered during the real-server trial. |
| X4 | All | Support acts without conflict. | Lune tools over Open Cloud: read, decode, freeze, and leave an order in the key. Their request rate is limited. | Support exercise. |
| X5 | All (simple form). Extended if ids appear elsewhere | Right to erasure (GDPR). | An erasure webhook. An "erased" marker that is stronger than the lock, **written as a record before the key is removed**: a session connected during the erasure is fenced by a stored value and not only by an absence (Geode keeps such a marker). Then deletion of the key, with a proof returned. The versions of a deleted key still live for 30 days. If the game keeps the id in other keys (trades, leaderboards, worlds): extended erasure, or a pseudonym. | Erasure scenario with the player connected. |
| X6 | Nobody in version 1 | Data older than 30 days. | The latest version never expires. Weekly copies only if a game needs them later. | Decision reviewed at release. |

## 8. Proofs and adoption

- **A deterministic simulation bench in Lune**, starting from KeepBlox's. It has a fake DataStore with conflicts, throttling, a full queue, writes that succeed but report an error, and the read cache of section 0. Each server has its own clock, with drift. Servers freeze and wake up. Players change server. Invariants are checked on the whole history. The scenarios of a module only run when the module is turned on.
- **A DataStore conformance suite**, shared by the fake and the real service: conflicts and the transform run again, `nil` that cancels, error codes, the hourly version, `UpdatedTime`, rate limits. It runs on the fake in Lune and on the **real DataStore through a Lune runner and Open Cloud Luau Execution**, in a dedicated test place. Nine of its fourteen cases run there; the others need injected faults, limits small enough to reach, or a wait for the next UTC hour. The same run makes the measurements of section 0. A difference proves that the simulation lies. Two runs so far, and the fake follows their answers ([`bench.md`](bench.md)).
- **Integration tests on the real DataStore** by the same route, before the trial with players. Several Open Cloud tasks in parallel play several servers. They use a dedicated test experience and stores named per run (N3). The Open Cloud key lives only in the CI secrets or on the maintainer's main machine, never on a machine that runs long trials.
- **Mutation testing.** The suite must detect every mutation of the code.
- **TLA+ specifications** of the session handover and of the transfers with the transaction, checked with TLC: eight models pass, the largest over 73 million distinct states, and 21 deliberately broken variants each fail as they must. The holes the models found changed P2, P4, T2 and T3 in version 5. A model proves the protocol on small sizes and nothing about the Luau code, so each broken variant must also exist as a mutation that a bench scenario catches. Properties, traces and results are in [`spec/README.md`](../spec/README.md).
- **A trial on real servers** before any adoption. A simulated bench only tests its own simulations.
- **Parameters measured by the bench** before version 1: lease duration, margins, renewal period (which is the save interval and the maximum accepted loss, E3), wait on join, load timeout, cache window, per-player limits, maximum sizes. The lease and its margins must also keep the condition the model gives: (lease + margin) / (lease - margin) is at least the ratio between the fastest and the slowest server clock.
- **Gradual adoption.** The owner's games move one at a time, behind a facade that keeps their existing call sites, starting with the features that handle currency and purchases. A game's previous library stays as a fallback only if it can still read the format.

## 9. Player identity and store naming (core)

**Context.** Roblox is introducing Scoped User Identifiers ([announcement](https://devforum.roblox.com/t/update-on-safety-privacy-introducing-scoped-user-identifiers/4677155), 2026-06-10, updated 2026-09-01). New players receive an id that is specific to each experience. Existing players keep their global id. DataStores keyed by `UserId` keep working. What breaks is anything that assumes an id means the same player from one game to another. To be checked again against the documentation before the code is written.

| Id | Guarantee | Means | Test |
|---|---|---|---|
| N1 | A player's id is used in one place only. | One function builds a player's key, and it has an inverse. | Round trip, with a global id and with a scoped id. |
| N2 | No data assumes an id is valid from one game to another. | Links between games go through an account identifier of our own, or through Account Linking. Nothing of value is carried in `TeleportData`. | Scenario: player with a scoped id. |
| N3 | The store name and the key are decided from the context, in one place. | A naming function (environment, data version, Studio, place, player, tester, test run) with its inverse. Studio never touches production. | A table of contexts; Studio refused on production. |
| N4 | A fresh profile or an isolated tester needs no code change. | Overrides through configuration. | Scenario: isolated tester. |
| N5 | Changing a name loses nothing silently. | Before release, a reset that is a stated decision. After release, a migration. A manifest, kept in a fixed store, lists the store names the game has used per environment: a name missing from it while others are there is reported, and in production the start fails unless the configuration acknowledges the reset. | Scenario: name version changed. |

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
| [KeepBlox](https://github.com/XopoIII/KeepBlox) | XopoIII, MIT | The fault-injection bench: fake services, an invariant registry, ProfileStore as a reference and mutation testing (section 8). Also fencing by a session counter plus a lease counter, and the takeover as a conditional write on what was observed (P1, P3). The release request that names its target (P4), the revision stamp against a late copy of an old write (E2), and migrations with a way back (S3). |
| [DataForge](https://github.com/PepeElToro41/dataforge) | PepeElToro41, MIT | The two-phase protocol for a transaction across several keys, decided by one conditional write and resolved by the next reader (T2). |
| [Ledger](https://github.com/XoifaiI/Ledger) | XoifaiI, MIT | Named, idempotent operations whose outcome is kept in the value (A4, E2), an observable unresolved state (A6), and the use of TLA+ for the protocol (section 8). |
| [DataKeep](https://github.com/noahrepublic/DataKeep) | noahrepublic, MIT | The release request written in the key itself, which removes the dependency on MessagingService (P4). |
| [Branch](https://github.com/PraxPrix-Studios/Branch-Framework) | PraxPrix-Studios, MIT | Migrations that run on a copy adopted only if all of them succeed, with a stored version number that never goes down (S2, S3). |
| DataStack (Wally package `itzbbbbas/datastack`, no public repository) | itzbbbbas, MIT, a fork of DataForge | The refusal before the lock: the acquisition checks that this server knows every named migration of the record before it writes anything (S3). The shape of fault injection shipped to games, `failNext(..., "before" \| "after")` (A8). A restore that refuses a live lock or a pending transaction (X2). |
| [Geode](https://github.com/qvyra/geode) | qvyra, MIT | `lastSession = { session, revision }` kept in the record, which resolves an unknown outcome at the next read (E1). Contract suites run on the fake services and on the real ones through Open Cloud (section 8). Its observations of the real service, which our own runs then confirmed (section 0). The erasure marker kept in the key (X5). |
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

## Changelog

Ids are never renumbered. A new requirement takes the next free id of its section.

- **Version 3** (2026-11-30). First English version. A scope ("for whom") on every requirement, and the split between the core and the modules.
- **Version 4** (2026-11-30). After the study of ten more libraries and six DevForum threads: the absent lock that is nobody's (P1), `lastSession` (E1), the shutdown lessons (E4, P4), the abort written before a lock is lifted (T2), the refusal before the lock (S3), `failNext` shipped to games (A8), the two halves of the future `shared` mode (P6), restore and erasure made exact (X2, X5), the conformance specs and the integration tests on the real service (section 8), five more credits.
- **Version 5** (2026-11-30). Carries sections 15 to 17 of [`design.md`](design.md): the deviations accepted, the additions, the fixes forced by the model checker, and the answers of runs 1 and 2 on the real service.
  - **Section 0.** A table of the facts measured on the real service, each with the run that measured it: the read cache, the atomic commit after a stale read, call costs, the startup budget, `Version` against `ListVersionsAsync`, key info cleared by a transform, the throughput limit of a key not confirmed. The "to verify" bullet is gone, and a list of what is still open replaces it.
  - **A1.** `applyAll`: a change to several slices of one player is synchronous and all or nothing. Loads and releases are named among the asynchronous calls.
  - **A2.** Optional slice fields `uniques` and `maxBytes`, and the way back of a migration.
  - **A3.** In production, a plain update that lowers a total is applied, counted and reported. It is still refused in Studio and in tests.
  - **A5.** Two more signals: an unknown outcome resolved, and the freeze of value starting or ending.
  - **A6.** A pending result can settle as `unresolved`; a transaction reports what its participants hold.
  - **A9** (new). The game can ask whether value may leave a profile, and is told when that changes.
  - **P1.** `SetAsync` is never used on a record, with one exception for derived data outside records (leaderboard entries). The epoch stays in the key when the record is released. A write cancels on a changed owner or epoch.
  - **P2.** The lease counts from before the send and only on a confirmed write, with the larger of two local durations. Value is frozen during a release. No lease on an acquisition adopted from an earlier attempt until its first `Saved` (model checker).
  - **P3.** The wait counts from the return of the observation, with the smaller of two local durations. The age credit from two `UpdatedTime` stamps of the service is allowed, and off until verified.
  - **P4.** The release request names its target session and epoch. It is reported by the write that reads it, not obeyed: the holder closes its exits, then saves and releases in one write (model checker). A release names the session it ends. A load gives up past a bound.
  - **P5.** "No kick" holds for players already in a session. A load that cannot finish sends the arriving player away.
  - **P7** (new, core). A value from the read cache never ends a session, refuses a load or shortens a takeover: a cancel that ends something is confirmed on a fresh read, polls are fresh reads, a lost write stays detectable.
  - **E1.** `Failed` means "cannot have landed", by a table of error codes. Anything else is `Unknown`.
  - **E2.** The guarantee also covers a late copy of an old write: the revision check. Deliveries of a pair are sent strictly in order.
  - **E3.** The periodic save and the renewal are one write, so a crash loses at most one renewal period.
  - **E7.** The size limit is the slice's `maxBytes`, with a default.
  - **T1.** A dropped item stays in the dropper's record until it is picked up, and the pick-up is a transfer.
  - **T2.** Scope: in version 1, only records the coordinating server holds. A record remembers the outcome of its transactions and refuses a late prepare. The result comes from the participants, never from the decision key (both from the model checker). Reservation by slice replaces "items are reserved".
  - **T3.** Deposits strictly in sequence (model checker). Parked credits. No unattended sweeper in version 1: the owner, the next load of the source, or a tool given keys.
  - **T4.** A short session compacts a record no server holds for long.
  - **T6.** The sweep of orphan transactions works through short sessions and leaves live holders alone.
  - **I1.** Unique identifiers are declared by the slice (`uniques`).
  - **S3.** A two-step migration declares its way back, and saves keep the old shape until activation.
  - **X5.** The erased marker is written as a record before the key is removed.
  - **N5.** The manifest of store names, and the reset acknowledged in the configuration.
  - **Scope table and terms.** The core gains A9 and P7. The transfers row states the limit of T2. New terms "Revision" and "Fresh read"; "Lease" and "Freeze of value" follow P2.
  - **Section 8.** The conformance suite runs on the real service through a Lune runner, not jest, and its two runs are recorded. The TLA+ specifications exist, with their results. The parameter list gains the load timeout, the cache window and the margin condition of the model.
  - **Credits.** KeepBlox for the request that names its target, the revision stamp and the way back of a migration. Geode's observations are confirmed, and its erasure marker is credited.
  - **Kept in the design only.** Relative requires (item 7): a code convention that serves A8 and guarantees nothing by itself. Where the epoch is stored in the record (item 8): a field layout, of which P1 keeps the rule that the epoch survives a release. The exact names and signatures of the API calls (item 16): A1, A5, A9 and P4 state what the game can do, the design names the calls. Local delivery of a transfer to a record the same server holds (item 18): one write saved, with the guarantees of T1 and T3 unchanged. The four changes to the bench (item 23): they alter the adapter interface of the bench and no guarantee. The parameter and option names of the read cache (item 24): P7 states the rules, the design the constants.
- **Version 6** (2026-11-30). What a slice can store, copy and freeze, measured in [`values.md`](values.md).
  - **A2.** Optional slice field `refuseBuffers`.
  - **E7.** A buffer is storable; every copy of a value copies its buffers; a live value never holds one (it cannot be frozen), and `codecs.bytes` stores binary data held in a string. A string that is not UTF-8 is refused at the edit, not at the save. The size checked is the length of `HttpService:JSONEncode`, through the services, so it is the size Roblox computes (the bench emulates it). Conformance cases measure the encoding of buffers, the limit, and bad strings on the real service. The arguments of a transfer or a drop that hold a buffer are refused before the debit.
  - **Section 0.** How `JSONEncode` writes a buffer, measured by run gh-46513061746-1: zstd level 1, `zbase64` when the frame is 2 bytes shorter or more, a limit on the JSON length that refuses from 4,194,304 bytes; the throughput of a key still not reached; strings that are not UTF-8 refused by `utf8.len`, `JSONEncode`, `SetAsync` and `UpdateAsync` (error 104) and never stored altered, and how `JSONEncode` escapes a string, both measured by run gh-46517916898-1 and checked by `refusesInvalidUtf8` at every run.
  - **S4.** Plain JSON stays the default. The codecs of Roblox datatypes are shipped, and a compact codec that packs a slice into one buffer is opt-in and versioned, for a slice measured to gain from it. A record and the plain codec take the default they encode, so a game gets a typed codec with no annotation; an enum codec takes an optional fallback item for an item Roblox removes.
  - **Kept in the design only.** Values handed out are deep-frozen by default in every environment, no longer only in Studio and tests: measured at under 2% of the check an edit already pays, with no change on the bench (design 9.1).
