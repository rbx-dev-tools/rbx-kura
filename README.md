Receipts and transfers run on the core in the bench ([`docs/transfers.md`](docs/transfers.md)). Trades (transactions across keys, `src/modules/transactions`) are built on the same interface and run on the core in their own scenarios ([`docs/transactions.md`](docs/transactions.md)) |# rbx-playerdata

Player data for Roblox games that does not lose or duplicate what players own.

> **Experimental. Do not use in production.** Nothing here is published to Wally or
> pesde yet, and the name is a working name. The library will not be called ready
> until its fault-injection bench and a trial on real servers both pass.

Documentation: <https://rbx-dev-tools.github.io/rbx-playerdata/>

## Why another data library

Every Roblox data library we studied can still duplicate or lose value in some
situation, because of what DataStore does not offer: no transaction across two
keys, no fencing token, clocks that differ between servers, and servers that
freeze or lose one service but not the others. The common failure is a server
that lost ownership of a player without knowing it and keeps serving that player
from memory for a few seconds or a few minutes.

This library starts from that list of failures rather than from an API:

1. **Prove it first.** A deterministic simulation in Lune injects the failures
   (write conflicts, throttling, a write that succeeds but returns an error,
   frozen and resumed servers, clock skew, service outages) and checks invariants
   on the whole history: one owner per record, nothing granted twice, value
   conserved across transfers.
2. **A small core.** Ownership, conditional writes and data transforms. Everything
   else (receipts, gifts, trades, leaderboards, analytics) plugs in as a module a
   game turns on only if it needs it.
3. **Simple to use.** A feature declares its slice of the player's data in a few
   lines; reads and updates are synchronous in memory; anything that moves value
   out of a profile is a named operation the library can guard, audit and count.

## Status

| Step | State |
|---|---|
| Requirements | written and reviewed ([`docs/requirements.md`](docs/requirements.md)) |
| Fault-injection bench, run against ProfileStore as a baseline | built and run in simulation: 50 scenarios, invariants on the recorded history, a data store conformance suite ([`docs/bench.md`](docs/bench.md)); baseline on ProfileStore as patched by Scribe in [`docs/bench-baseline.md`](docs/bench-baseline.md). The conformance suite runs on the real service through Open Cloud (`.github/workflows/conformance.yml`); the fake follows its first run, and one question it raised is pending |
| Core (ownership, writes, slices) | version 1, session mode, built in `src/` from [`docs/design.md`](docs/design.md): the record, the three conditional writes, the lease, the handover between servers, slices, named operations, signals. It runs in Lune on injected services (`src/testing`), has its specs next to its files, and is the third adapter of the bench (`--adapter playerdata`). The port over the real engine is written and only run on a fake engine: nothing here has run in Roblox yet |
| Modules | receipts, switches, audit events, transfers (the inbox) and dropped items, built on the plug-in interface of the core (`playerData.host`) with their specs (`src/modules`). Receipts and transfers run on the core in the bench ([`docs/transfers.md`](docs/transfers.md)). Trades (transactions across keys): not started |
| Values | buffers stored, copied and counted; codecs of Roblox datatypes and an opt-in compact codec (`src/modules/codecs`); values frozen in every environment by default, with the measures in [`docs/values.md`](docs/values.md) |
| Trial on real servers | not started |

## License

[MPL-2.0](LICENSE). Code derived from other projects keeps its original license
notice; see [`THIRD-PARTY.md`](THIRD-PARTY.md).
