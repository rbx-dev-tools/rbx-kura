# Modules as plug-ins

The core knows ownership, conditional writes, slices and operations, and nothing else. Every other feature is a **module** that a game turns on only if it needs it. A game without trades loads no trade code, and its records carry no trade fields.

| Module | For which games | Requirements |
|---|---|---|
| [Receipts](../modules/receipts.md) | Any game that sells developer products | T5, T6 |
| [Transfers and dropped items](../modules/transfers.md) | Games with gifts, items another player can pick up, deposits into another key | T1, T3, T4, I1 |
| [Trades](../modules/trades.md) | Games where two players exchange items, all or nothing | T2, T6 |
| [Audit events](../modules/audit-and-switches.md#audit-events) | Every game in production, to see its economy | A4, I2, I5 |
| [Switches](../modules/audit-and-switches.md#switches) | Every game in production, to turn a feature off live | X1 |

Every module is created from the one entry of the library, on the instance: `PlayerData.createReceipts(playerData)`, `PlayerData.createInbox(playerData)`. Receipts and transfers are ready to use; trades, dropped items, audit, switches and player text are written, tested on the core, and still hardening.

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
