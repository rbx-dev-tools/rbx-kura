# KuraStore

Data for Roblox games, players, worlds, regions or indexes, that does not lose or duplicate what players own.

> **Version 0.1.0, before 1.0.** The API a game writes against is final for 0.1
> ([`CHANGELOG.md`](CHANGELOG.md)), and the table below says what is ready to use
> today and what is not done yet. It installs from this repository's git tags with pesde,
> never from a registry, and no game with live players runs on it yet: start with a game in
> development.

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

The core and each module are packages of their own, installed from git with pesde: a game
takes only the modules it wants ([Installation](docs/installation.md)).

Start with [Getting started](docs/getting-started.md): a small game built one step at a
time, from a first saved value to a shop, a developer product and gifts. Then [the
example game](docs/guides/example-game.md), the same game structured so its own specs
can run it, [the recipes](docs/guides/recipes.md), [Studio and
testing](docs/guides/studio-and-testing.md),
[troubleshooting](docs/guides/troubleshooting.md), and the references of the
[options](docs/reference/options.md) and [reasons](docs/reference/reasons.md).

It has run in Lune (specs and the fault-injection bench), on live Roblox servers
(the core's protocol, through Open Cloud:
[requirements, section 0](docs/requirements.md#0-platform-constraints)) and in
Studio playtests with real clients (the
[`test/studio` branch](https://github.com/rbx-dev-tools/rbx-playerdata/tree/test/studio),
not merged yet). A Studio test with several players works: its players have
negative ids, accepted in the `studio` environment only
([Test players in Studio](docs/guides/studio-and-testing.md#test-players-in-studio)).

**Ready to use today**

| Part | What it gives | Proof |
|---|---|---|
| Core, session mode | slices, named operations, `read` / `update` / `apply` / `applyAll`, sessions with the handover between servers, `bindPlayers`, `teleportAsync`, signals, the options and the closed set of reasons; game code that yields is refused and its thread closed | specs next to each file; the fault-injection bench (`lune run bench -- sweep --adapter kura`, [`docs/bench.md`](docs/bench.md)); the core suite on live servers through Open Cloud |
| Typed API | `data` typed with no annotation and completion on every value, under both Luau solvers | `lune run completion` (luau-lsp as a language server) |
| Receipts | developer products: a purchase never lost, never granted twice; a grant that yields or raises is refused | specs and seeded stories on the core |
| Gifts (the inbox) | value from one record to another, delivered exactly once | specs and scenarios on the core ([`docs/transfers.md`](docs/transfers.md)) |
| Shared data (guilds, counters) | `Shared.create`: a value several servers write at once with no owner, each operation applied once; coins move between a record and a guild bank whole ([module page](docs/modules/shared.md)) | specs; bench scenarios `sharedBank`, `sharedCounter`, `sharedMembers` (10 seeds each, 0 violation); a real-server case wired into `conformance.yml` |
| Trades (transactions) | several records changed all or nothing, decided in a store the library keeps; steps checked against their operations under both solvers | specs, ten scenarios on the core under every fault the bench injects ([`docs/transactions.md`](docs/transactions.md)); a two-key trade is in the core suite on live servers, run by CI on main |
| Dropped items | an item on the ground stays in its owner's record until someone picks it up | specs and the drop scenarios on the core ([`docs/transfers.md`](docs/transfers.md)) |
| Values and serializers | values frozen by default, buffers, the serializer combinators, an opt-in compact serializer; serializers of Roblox types as a [recipe page](docs/guides/roblox-serializers.md) | [`docs/values.md`](docs/values.md) |
| Testing entry | the memory world with failure injection, `checkDeclarations`, `checkGameCode`, the snapshot test and `checkMigrations`, for a game's own Lune specs | the specs of the example game and of every page's examples run on it |
| Orders, holds and refunds | an order placed from any server or over Open Cloud is applied once by the owner of the record; a hold stops value leaving; a refund is an order, refused with `NotGranted` for a purchase never granted ([module page](docs/modules/orders.md)) | specs; bench scenarios `ordersWhilePlaying` and `refund` under injected faults |
| Support tools of requirements section 7 | restore from a past version, export and erasure on request, the repair of a corrupt record ([recipes](docs/guides/recipes.md)) | specs; bench scenarios `restoreWhileHeld`, `erasureWhileHeld`, `repairWhileLoading`; a case for restore and erasure in the core suite on live servers, first run at the merge on main |
| Game passes | a permanent good only on a pass bought, never on a free trial; `observe` of a pass ([module page](docs/modules/game-passes.md)) | specs; bench scenario `passTrials` |
| User documentation | a step-by-step tutorial, every option and reason, each module, recipes, troubleshooting | each code block is a fixture the specs run or `lune run analyze` checks ([`bench/examples/docs`](bench/examples/docs)) |
| Switches | features turned off live; a two-step rollout keeps the last pair of versions it wrote while the switches cannot be read ([module page](docs/modules/audit-and-switches.md)) | specs; `switchOffDuringTrade` and `switchesUnreadable` on the core with its modules, ten seeds each |
| Audit events | one event per operation applied, handed in batches to your collector or to `AnalyticsService` | specs; `conservationAudit` and `valueCreatingBug` on the core with its modules |
| Player text | text stored raw with its author, shown only through the filter of the moment ([module page](docs/modules/player-text.md)) | specs and page fixtures on a fake filter; the real-service case `filterAbsentAuthor` is wired, its result not measured yet |
| The `rateLimit` plug-in | a cap per player on named operations ([module page](docs/modules/rate-limit.md)) | specs; `tradeSpam` and `soup` on the core with its modules |
| The `unlocked` mode | records with no owner and no lease, for data with no value such as settings | specs, the bench sweeps (`kura-unlocked`), a case of the core suite on live servers |
| The renewal period | the option `renewSeconds`, 10 to 30 s: fewer writes against more lost on a crash ([options](docs/reference/options.md#renewseconds)) | the lease and renewal scenarios at 20 and 30 s, and servers of both periods side by side (`renewalPeriodMixed`), ten seeds each |

**Not done yet**

| Part | State |
|---|---|
| A game with live players | not started |

## License

[MPL-2.0](LICENSE). Code derived from other projects keeps its original license
notice; see [`THIRD-PARTY.md`](THIRD-PARTY.md).
