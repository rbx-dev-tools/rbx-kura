# Modules as plug-ins

The core knows ownership, conditional writes, slices and operations, and nothing else. Every other feature is a **module** that a game turns on only if it needs it. A game without trades loads no trade code, and its records carry no trade fields.

| Module | For which games | Requirements |
|---|---|---|
| [Receipts](../modules/receipts.md) | Any game that sells developer products | T5, T6 |
| [Game passes](../modules/game-passes.md) | Games that sell game passes | T7 |
| [Transfers and dropped items](../modules/transfers.md) | Games with gifts, items another player can pick up, deposits into another key | T1, T3, T4, I1 |
| [Orders](../modules/orders.md) | Any game with support, event rewards, compensations, codes or refunds: a change asked for a player who may be anywhere | T3, T6, X4 |
| [Trades](../modules/trades.md) | Games where two players exchange items, all or nothing | T2, T6 |
| [Shared data](../modules/shared.md) | Games with guilds, clans or global counters: a value several servers write at once, with no owner | P6 |
| [Audit events](../modules/audit-and-switches.md#audit-events) | Every game in production, to see its economy | A4, I2, I5 |
| [Switches](../modules/audit-and-switches.md#switches) | Every game in production, to turn a feature off live | X1 |
| [Player text](../modules/player-text.md) | Games where a player writes text others read | E11 |
| [Rate limit](../modules/rate-limit.md) | Games that limit how often a player may do something | E6 |

Every module is a **package of its own**, beside the core package `Kura`: a game installs the core and only the modules it wants, from the same git tag ([Installation](../installation.md)), and creates each one on the instance: `Receipts.create(store)`, `Inbox.create(store)`. Receipts and transfers are ready to use; trades, dropped items, audit, switches and player text are written, tested on the core, and still hardening.

## Turning a module on

A game requires the core, `Kura`, and the entry of each module it installed, and turns a module on by calling its `create` function on the instance. The core loads no module: a module a game did not install is not in its place at all, and one it installed but never creates costs nothing at run time: it registers no plug-in, and its zone never appears in a record.

```luau
local Kura = require(ServerStorage.Packages.Kura)
local Receipts = require(ServerStorage.Packages.Receipts)

local store = Kura.createStore({ storeName = "mygame" })
local receipts = Receipts.create(store)
```

Every module follows one rule: the package is `kura/<name>` in the folder `modules/<name>` of the repository, its entry is required under the alias the game gives it in its `pesde.toml` (the pages use the name below), and `create(store, ...)` turns it on.

| Module | Package and folder | What its entry gives | Depends on |
|---|---|---|---|
| receipts | `kura/receipts`, `modules/receipts` | `create` | |
| game passes | `kura/game_passes`, `modules/gamePasses` | `create` | |
| inbox | `kura/inbox`, `modules/inbox` | `create`, and `sweepOutbox` for a tool | |
| gifts | `kura/gifts`, `modules/gifts` | `create` | inbox, receipts |
| drops | `kura/drops`, `modules/drops` | `create` | inbox |
| orders | `kura/orders`, `modules/orders` | `create` | |
| transactions | `kura/transactions`, `modules/transactions` | `create`, and `sweepTransactions` for a tool | |
| shared | `kura/shared`, `modules/shared` | `create` | |
| audit | `kura/audit`, `modules/audit` | `create`, `createAnalyticsSink`, `mapEconomyEvents` | |
| switches | `kura/switches`, `modules/switches` | `create` | |
| player text | `kura/player_text`, `modules/playerText` | `create` | |
| rate limit | `kura/rate_limit`, `modules/rateLimit` | `create` | |

Every module depends on the core; pesde installs what a module depends on with it. A game lists every module it creates: gifts take the handles of the inbox and the receipts, so a game with gifts lists all three. The core itself keeps what is not a module: the serializers (`Kura.serializers`: the combinators of a serializer, `record`, `array`, `map`, `bytes` and the compact form; the serializers of Roblox types are a [recipe page](../guides/roblox-serializers.md)), and `Kura.createRobloxTextFilter`, the text filter of the engine.

Each module entry exports the types of its module (`Receipts.Receipts`, `Receipts.ReceiptInfo`, `GamePasses.Ownership`...). What a game's specs use, `createMemoryWorld`, `checkDeclarations` and `checkGameCode`, is the entry `testing`, which `Kura.loadTesting()` loads on demand, and whose types the core names (`Kura.MemoryWorld`, `Kura.SnapshotFiles`). A file inside a package other than its entry is not an entry: its path may change from one version to the next.

A module reaches the core only the way a third-party plug-in would: through the entry of `Kura`, its store, the store's `host` (below), and `Kura.plugin`, the parts of the core a module builds on (the stored record, `readRecord` and `writeRecord`, and the generic helpers of the core). A game never needs `Kura.plugin`; a change of it is a change of the public surface, listed in the changelog.

## How a module plugs in

A module is built on an instance:

```luau
local receipts = Receipts.create(store)
```

It registers a **plug-in** with the core and returns its own API. The core calls a plug-in at a few fixed points and knows nothing else about it:

| Point | What the plug-in does there |
|---|---|
| its **zones** | the fields of the record's header it owns (`receipts`, `inbox`, `tx`...) |
| snapshot and merge | what its zones become in each save, from the stored value and from memory. The merge runs inside the write, so a zone that other servers may also write (an inbox) is merged, not overwritten. |
| after a save | what to do once the outcome of a write is known: answer a purchase, confirm a delivery |
| at load | finish what a previous server left: deliver an outbox, resolve a trade, before the player is announced as loaded |
| move blocked | a reason value may not move, for the whole record or for one slice |
| before close | finish or hand over its work within the shutdown budget |

A zone the server has no plug-in for is carried through every write unchanged. So a place of the universe that does not load a module never destroys that module's data.

## Why this shape

- **A simple game gets a simple library.** The heavy protections switch on only where they are needed; the [scope table of the requirements](../requirements.md#core-and-modules) says which block applies to which game.
- **Each module is proved on its own.** A module has its own scenarios on the bench, which only run when it is turned on.
- **The core stays small enough to prove.** The session handover is model-checked; adding a feature does not touch it.
