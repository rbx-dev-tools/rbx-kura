Receipts and transfers run on the core in the bench ([`docs/transfers.md`](docs/transfers.md)). Trades (transactions across keys, `src/modules/transactions`) are built on the same interface and run on the core in their own scenarios ([`docs/transactions.md`](docs/transactions.md)) |# rbx-playerdata

Player data for Roblox games that does not lose or duplicate what players own.

> **Version 0.1.0, before 1.0.** The API a game writes against is final for 0.1
> ([`CHANGELOG.md`](CHANGELOG.md)), and the table below says what is ready to use
> today and what is still hardening. Nothing is published to Wally or pesde yet,
> and no game with live players runs on it yet: start with a game in development.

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

Start with [Getting started](docs/getting-started.md): install, one complete game
file, and every call explained. Then [the recipes](docs/guides/recipes.md), [Studio
and testing](docs/guides/studio-and-testing.md),
[troubleshooting](docs/guides/troubleshooting.md), and the references of the
[options](docs/reference/options.md) and [reasons](docs/reference/reasons.md).

It has run in Lune (specs and the fault-injection bench), on live Roblox servers
(the core's protocol, through Open Cloud:
[requirements, section 0](docs/requirements.md#0-platform-constraints)) and in
Studio playtests with real clients (the
[`test/studio` branch](https://github.com/rbx-dev-tools/rbx-playerdata/tree/test/studio),
not merged yet). A Studio test with several players is
[refused in this version](docs/guides/studio-and-testing.md#test-players-in-studio):
play solo.

**Ready to use today**

| Part | What it gives | Proof |
|---|---|---|
| Core, session mode | slices, named operations, `read` / `update` / `apply` / `applyAll`, sessions with the handover between servers, `bindPlayers`, `teleportAsync`, signals, the options and the closed set of reasons | specs next to each file; the fault-injection bench (`lune run bench -- sweep --adapter playerdata`, [`docs/bench.md`](docs/bench.md)); the core suite on live servers through Open Cloud |
| Typed API | `data` typed with no annotation and completion on every value, under both Luau solvers | `lune run completion` (luau-lsp as a language server) |
| Receipts | developer products: a purchase never lost, never granted twice; a grant that yields or raises is refused | specs and seeded stories on the core |
| Gifts (the inbox) | value from one record to another, delivered exactly once | specs and scenarios on the core ([`docs/transfers.md`](docs/transfers.md)) |
| Values and codecs | values frozen by default, buffers, codecs of Roblox datatypes, an opt-in compact codec | [`docs/values.md`](docs/values.md) |
| Testing entry | the memory world with failure injection and `checkDeclarations`, for a game's own Lune specs | the example game's spec runs on it |
| User documentation | every option and reason, each module, recipes, troubleshooting | each code block is a fixture the specs run or `lune run analyze` checks ([`bench/examples/docs`](bench/examples/docs)) |

**Still hardening** (written, tested on the core, signatures may still move)

| Part | State |
|---|---|
| Trades (transactions), dropped items | run on the core in their own scenarios ([`docs/transactions.md`](docs/transactions.md)); the game supplies the decision store |
| Audit events, switches, player text, the `rateLimit` plug-in | specs only; no game runs on them yet |
| The `unlocked` mode | specs and bench scenarios; for data with no value |
| Yield detection outside receipts | a yield in game code is refused, but the yielded thread is closed only for the grant of a purchase |
| The renewal period | a constant (10 s), not an option yet |
| Refunds, game passes, the support tools of requirements section 7 | not started |
| A game with live players, a published package | not started |

## License

[MPL-2.0](LICENSE). Code derived from other projects keeps its original license
notice; see [`THIRD-PARTY.md`](THIRD-PARTY.md).
