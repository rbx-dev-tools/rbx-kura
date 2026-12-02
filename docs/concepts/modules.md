# Modules as plug-ins

The core keeps a player's data: slices, operations, sessions and saves, and nothing else. Every other feature is a **module**, an optional package a game adds only if it needs it. A game without trades loads no trade code, and its records carry no trade data.

| Module | For which games | What it keeps |
|---|---|---|
| [Receipts](../modules/receipts.md) | Any game that sells developer products | A purchase is never lost and never granted twice |
| [Game passes](../modules/game-passes.md) | Games that sell game passes | A permanent good only for a pass really bought |
| [Gifts and dropped items](../modules/transfers.md) | Games with gifts, items another player can pick up, deposits | Value leaves one player and reaches the other exactly once, even across servers and crashes |
| [Orders, holds and refunds](../modules/orders.md) | Games with support, event rewards, compensations or refunds | A change asked for a player who may be anywhere is applied once |
| [Trades](../modules/trades.md) | Games where two players exchange items | All or nothing: both sides change, or neither |
| [Shared data](../modules/shared.md) | Games with guilds, clans or global counters | A value several servers write at once, each change applied once |
| [Audit events](../modules/audit-and-switches.md#audit-events) | Every game in production | One event per change of value, to watch the economy |
| [Switches](../modules/audit-and-switches.md#switches) | Every game in production | A feature turned off live, without a new build |
| [Player text](../modules/player-text.md) | Games where players write text others see | Text kept as written, shown only through the filter of the moment |
| [Rate limit](../modules/rate-limit.md) | Games whose players can repeat a gesture that writes or moves value | A cap per player on the operations you name |

Each module page says how to add the module to your game and what it gives.

## Turning a module on

A module is turned on by creating it on your store, before any player is loaded, as the [getting started](../getting-started.md) page does with receipts:

```luau
local receipts = Kura.createReceipts(store)
```

A module you never create costs nothing: it registers nothing with the core, and its data never appears in a record. What a game's own specs use (the memory world, `checkDeclarations`, `checkGameCode`, the snapshot test) is the separate `testing` entry, which a game server never loads.

## How a module plugs in

Creating a module registers a **plug-in** with the core, and returns the module's own calls. The core calls a plug-in at a few fixed points and knows nothing else about it:

| Point | What the plug-in does there |
|---|---|
| its **zones** | the parts of the record it owns, beside the slices: the purchase ids of receipts, the outgoing gifts of the inbox |
| each save | what its zones become in this write. It runs inside the write, so the purchase id is saved in the same write as the coins it granted, and a zone other servers also write (an inbox) is merged, not overwritten. |
| after a save | what to do once the write is known to have landed: tell Roblox a purchase went through, confirm a delivery |
| at load | finish what a previous server left: deliver outgoing gifts, settle a trade, before the player is announced as loaded |
| moves of value | a reason value may not move for now, for the whole record or for one slice |
| before close | finish or hand over its work within the shutdown time |

A zone the server has no plug-in for is carried through every write unchanged. So a place of your game that does not load a module never destroys that module's data.

[Writing a plug-in](../guides/writing-a-plugin.md) shows how to use these points yourself, from a simple rule to a module with data of its own.

## Why this shape

- **A simple game gets a simple library.** The heavy protections are there only for the games that need them.
- **Each module is tested on its own.** A module has its own scenarios on the library's fault-injection bench, which run only with the module turned on.
- **The core stays small enough to prove.** How a player's data passes from one server to the next is checked by a model; adding a module does not touch it.
