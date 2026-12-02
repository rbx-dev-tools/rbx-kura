# Modules

The core keeps a player's data: slices, operations, sessions and saves. Every other feature (purchases, gifts, trades, guilds) is a **module**, a package of its own that a game installs and turns on only if it needs it:

<!-- example: concepts/turnOnReceipts -->
```luau
local Kura = require(ServerStorage.Packages.Kura)
local Receipts = require(ServerStorage.Packages.Receipts)

local store = Kura.createStore({ storeName = "mygame" })
local receipts = Receipts.create(store) -- the receipts module is on for this store
```

Create each module on your store before any player is loaded. A module you never create costs nothing: no code runs, and its data never appears in a player's key. When it is on, it keeps its own fields in `meta`, saved in the same write as the change they belong to. For receipts, the purchase ids:

```json
{ "data": { "coins": { "balance": 500 } }, "meta": { "receipts": { "a1b2c3": 1 } } }
```

## Which module for what

| Module | Package (`path`) | For which games | What it keeps |
|---|---|---|---|
| [Receipts](../modules/receipts.md) | `modules/receipts` | Games that sell developer products | A purchase is never lost and never granted twice |
| [Game passes](../modules/game-passes.md) | `modules/gamePasses` | Games that sell game passes | A permanent good only for a pass really bought |
| [Inbox, gifts and drops](../modules/transfers.md) | `modules/inbox`, `modules/gifts`, `modules/drops` | Gifts between players, items another player can pick up | Value leaves one player and reaches the other exactly once |
| [Orders, holds and refunds](../modules/orders.md) | `modules/orders` | Support, compensations, refunds | A change asked for a player who may be anywhere is applied once |
| [Trades](../modules/trades.md) | `modules/transactions` | Two players exchanging items | Both sides change, or neither |
| [Shared data](../modules/shared.md) | `modules/shared` | Guilds, clans, global counters | A value several servers write at once, each change applied once |
| [Audit](../modules/audit-and-switches.md#audit-events) | `modules/audit` | Every game in production | One event per change of value, to watch the economy |
| [Switches](../modules/audit-and-switches.md#switches) | `modules/switches` | Every game in production | A feature turned off live, without a new build |
| [Player text](../modules/player-text.md) | `modules/playerText` | Text players write for others | Kept as written, shown through the filter of the moment |
| [Rate limit](../modules/rate-limit.md) | `modules/rateLimit` | Gestures a player can repeat | A cap per player on the operations you name |

Each module's entry gives `create(store, ...)`, and the inbox and the trades also give a sweep for a tool. A module brings what it depends on, but a game still lists every module it creates: gifts take the handles of the inbox and the receipts (`Gifts.create(store, receipts, inbox)`), so a game with gifts lists all three. [Installation](../installation.md) lists every package.

Each module entry also exports the types of its module (`Receipts.Receipts`, `Receipts.ReceiptInfo`...). Require only a package's entry: the other files of a package may move from one version to the next.

## How a module plugs in

Creating a module registers a **plug-in** with the core. The core calls it at a few fixed points and knows nothing else about it:

| Point | What the module does there |
|---|---|
| its **zones** | the fields of `meta` it owns: the purchase ids of receipts, the outgoing gifts of the inbox |
| each save | what its zones become in this write, so the purchase id is saved with the coins it granted, and a zone other servers also write (an inbox) is merged, not overwritten |
| after a save | what to do once the write landed: tell Roblox a purchase went through, confirm a delivery |
| at load | finish what a previous server left (deliver outgoing gifts, settle a trade) before the player is announced as loaded |
| moves of value | a reason value may not move for now ([When value can move](moving-value.md)) |
| before close | finish or hand over its work within the shutdown time |

A zone the server has no module for is carried through every write unchanged: a place of your game that does not load a module never destroys that module's data.

A module reaches the core only the way a third-party plug-in would: through the entry of `Kura`, the store, `store.host`, and `Kura.plugin`. A game never needs `Kura.plugin`. [Writing a plug-in](../guides/writing-a-plugin.md) shows how to write your own plug-in or module.

## Why this shape

- **A simple game gets a simple library.** The heavy protections are there only for the games that need them.
- **Each module is tested on its own**, with its own scenarios on the library's fault-injection bench.
- **The core stays small enough to prove.** How a player's data passes from one server to the next is checked by a model; adding a module does not touch it.
