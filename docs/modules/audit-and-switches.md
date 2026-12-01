# Audit and switches

!!! warning "Still hardening"
    Both modules are written with their specs and plug into the core (`PlayerData.createAudit`, `PlayerData.createSwitches`); no game runs on them yet, and their signatures may still move.

Two modules for every game in production: one to see the economy, one to turn a feature off while it is live.

## Audit events

Every [named operation](../concepts/operations.md) that is applied produces one event, in memory, at no request cost: the operation's name and category, the record, the measured difference of each total, the unique items in and out, the other record of a transfer, the build, the server and the time.

```luau
local audit = createAudit(playerData, sink)
```

The module hands events to a **sink** in batches: once a minute, when a batch is full, and at shutdown. Adding an event never yields and never raises; a sink that stops answering costs events, never memory or a frame. Lost batches are counted on both sides, so a gap is visible.

- For a modest game, `createAnalyticsSink` maps events to the economy events of `AnalyticsService`: a source when a total rises, a sink when it falls.
- For a large economy, a sink posts to the game's own collector, where totals can be checked outside the game servers and a wave of duplication shows within a day (requirements I2, I3).

The audit detects; it guarantees nothing. It is how a duplication born from a bug in the game's logic is found.

## Switches

A global store holds `{ [name]: boolean }`, written by a tool, never by a game server. Each server reads it every 30 seconds, and `switches.get(name)` answers synchronously from the last read.

| Switch | Effect when off |
|---|---|
| `shop` | Purchases answer `NotProcessedYet`. |
| `readOnly` | Every move of value is refused; saves continue. |
| `gifts`, `trades`, `deposits` | The channel of the transfers module is closed. |

The switches **fail closed**: until the first successful read, and after two minutes without one, every switch is off. That age is computed at each call, so a server that wakes from a freeze is closed before any of its threads acts. The delay before a change takes effect is at most the poll period plus a round trip.
