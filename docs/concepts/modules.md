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

Every module is created from the one entry of the library, on the instance: `PlayerData.createReceipts(playerData)`, `PlayerData.createInbox(playerData)`. Receipts and transfers are ready to use; trades, dropped items, audit, switches and player text are written, tested on the core, and still hardening.

## Turning a module on

A game requires one entry, `PlayerData`, and turns a module on by calling its `create<Module>` function on the instance. There is no other way to load a module. A module a game never creates costs nothing at run time: it registers no plug-in, and its zone never appears in a record.

```luau
local PlayerData = require(ServerStorage.PlayerData)

local playerData = PlayerData.createPlayerData({ game = "mygame", dataVersion = 1 })
local receipts = PlayerData.createReceipts(playerData)
```

| Module | What the entry gives |
|---|---|
| receipts | `createReceipts` |
| game passes | `createGamePasses` |
| inbox | `createInbox`, and `sweepOutbox` for a tool |
| drops | `createDrops` |
| transactions | `createTransactions`, and `sweepTransactions` for a tool |
| shared | `createShared` |
| audit | `createAudit`, `createAnalyticsSink`, `mapEconomyEvents` |
| switches | `createSwitches` |
| player text | `createPlayerText`, `createRobloxTextFilter` |
| codecs | `codecs`: the combinators of a codec (`record`, `array`, `map`), `bytes` and the compact form; the codecs of Roblox types are a [recipe page](../guides/roblox-codecs.md) |

The entry also exports the types of the modules (`PlayerData.Receipts`, `PlayerData.GamePasses`...). What a game's specs use, `createMemoryWorld`, `checkDeclarations` and `checkGameCode`, is the separate entry `testing`, which the main entry does not load. A file inside a module folder is not an entry: its path may change from one version to the next. The plug-in `rateLimit` is a package of its own, outside the library (`plugins/`).

## How a module plugs in

A module is built on an instance:

```luau
local receipts = PlayerData.createReceipts(playerData)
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
