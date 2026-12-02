# rbx-playerdata

Player data for Roblox games that does not lose or duplicate what players own. A feature declares its slice of the player's data in a few lines, reads and updates it synchronously in memory, and moves value through named operations the library can guard, count and audit.

With `playerData` your instance and `userId` a player:

<!-- example: home/firstSlice -->
```luau
local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
playerData.loadAsync(userId) -- in a game, `bindPlayers` loads each player who arrives

local held = playerData.read(userId, coins) -- never yields; nil when the player is not loaded
coins.update(userId, function(data) -- written by the next save
    return { balance = data.balance + 10 }
end)
```

[Getting started](getting-started.md){ .md-button .md-button--primary } [Recipes](guides/recipes.md){ .md-button } [Guarantees](guarantees.md){ .md-button }

## Why another data library

Every Roblox data library studied for this one can still duplicate or lose value in some situation, because of what DataStore does not offer: no transaction across two keys, no fencing token, clocks that differ between servers, and servers that freeze or lose one service but not the others. The common failure is a server that lost ownership of a player without knowing it, and keeps serving that player from memory for a few seconds or a few minutes.

This library starts from that list of failures rather than from an API. [Guarantees](guarantees.md) says what it promises and which scenario proves each promise; [Compared with ProfileStore](comparison.md) shows the numbers it has to beat.

**Proved before it is built.** Every guarantee has a scenario in a deterministic simulation that injects the failures Roblox servers really meet: write conflicts, throttling, a write that lands but returns an error, frozen servers, skewed clocks, outages. The handover between servers is also model-checked in TLA+.

**A stale server stops letting value out.** Two fences, not one: the record refuses writes from a server that lost it, and a local lease stops that server from handing out value from memory before it has heard. Players keep playing through an outage; only trades, gifts and the shop wait.

**A small core.** Ownership, conditional writes, slices and named operations. Receipts, gifts, trades, audit and switches are modules a game turns on only if it needs them.

## Status

Version 0.1.0, before 1.0. The API a game writes against is the one these pages show. The package is not published to Wally or pesde yet (install it as a [git submodule](getting-started.md#1-install)), and no game with live players runs on it yet: start with a game in development.

| Part | State | Where it has run |
|---|---|---|
| Core, session mode: slices, operations, sessions, the handover, teleports, signals | **ready to use** | specs, the [fault-injection bench](bench.md), [live Roblox servers](requirements.md#0-platform-constraints) through Open Cloud, [Studio playtests](https://github.com/rbx-dev-tools/rbx-playerdata/tree/test/studio) with real clients |
| [Receipts](modules/receipts.md), [gifts](modules/transfers.md), values and codecs, the [testing entry](guides/studio-and-testing.md#test-your-game-in-lune) | **ready to use** | specs and the bench, in Lune |
| [Trades](modules/trades.md), [dropped items](modules/transfers.md#dropped-items), [audit and switches](modules/audit-and-switches.md), [player text](modules/player-text.md), the `rateLimit` plug-in, the `unlocked` mode | still hardening: signatures may move | specs, and bench scenarios for some |
| [Orders, holds and refunds](modules/orders.md), [game passes](modules/game-passes.md), [support tools](guides/recipes.md) | **ready to use** | specs and the bench, in Lune; restore and erasure have a case in the suite on live servers, first run at the merge on main |

A Studio test with several players is [refused in this version](guides/studio-and-testing.md#test-players-in-studio): play solo.

---

A community library under [MPL-2.0](https://github.com/rbx-dev-tools/rbx-playerdata/blob/main/LICENSE), not affiliated with Roblox Corporation. Source on [GitHub](https://github.com/rbx-dev-tools/rbx-playerdata).
