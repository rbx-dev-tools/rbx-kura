# rbx-playerdata

Player data for Roblox games that does not lose or duplicate what players own. A feature declares its slice of the player's data in a few lines, reads and updates it synchronously in memory, and moves value through named operations the library can guard, count and audit.

```luau
local coins = playerData.slice({ key = "coins", default = { balance = 0 } })

local balance = playerData.read(userId, coins)          -- never yields
coins.update(userId, function(data)                     -- written by the next save
    return { balance = data.balance + 10 }
end)
```

[Getting started](getting-started.md){ .md-button .md-button--primary } [Guarantees](guarantees.md){ .md-button }

!!! warning "Before 1.0"
    Version 0.1.0 is not published to Wally or pesde yet, and the name is a working name. The core passes its fault-injection bench, and its protocol ran on live Roblox servers through Open Cloud; no game with players has run on the library yet. Use it in a game in development, not in one with a live economy.

**Proved before it is built.** Every guarantee has a scenario in a deterministic simulation that injects the failures Roblox servers really meet: write conflicts, throttling, a write that lands but returns an error, frozen servers, skewed clocks, outages. The handover between servers is also model-checked in TLA+.

**A stale server stops letting value out.** Two fences, not one: the record refuses writes from a server that lost it, and a local lease stops that server from handing out value from memory before it has heard. Players keep playing through an outage; only trades, gifts and the shop wait.

**A small core.** Ownership, conditional writes, slices and named operations. Receipts, gifts, trades, audit and switches are modules a game turns on only if it needs them.

## Why another data library

Every Roblox data library studied for this one can still duplicate or lose value in some situation, because of what DataStore does not offer: no transaction across two keys, no fencing token, clocks that differ between servers, and servers that freeze or lose one service but not the others. The common failure is a server that lost ownership of a player without knowing it, and keeps serving that player from memory for a few seconds or a few minutes.

This library starts from that list of failures rather than from an API. [Guarantees](guarantees.md) says what it promises and which scenario proves each promise; [Compared with ProfileStore](comparison.md) shows the numbers it has to beat.

## Status

| Part | State |
|---|---|
| Requirements | written and reviewed ([Requirements](requirements.md)) |
| Fault-injection bench | 23 scenarios with invariants on the recorded history, run against ProfileStore as a baseline ([The bench](bench.md)) |
| Core, session mode | ready to use: slices, operations, sessions, the handover, teleports, signals. Runs in Lune, on the bench, and its protocol on live servers through Open Cloud |
| Receipts, gifts (the inbox), codecs | ready to use, on the core |
| Trades, dropped items, audit, switches, player text, the `unlocked` mode | written and tested on the core; still hardening |
| A game with real players | not started |

---

A community library under [MPL-2.0](https://github.com/rbx-dev-tools/rbx-playerdata/blob/main/LICENSE), not affiliated with Roblox Corporation. Source on [GitHub](https://github.com/rbx-dev-tools/rbx-playerdata).
