---
template: home.html
hide:
  - navigation
  - toc
---

<div class="pd-hero" markdown>
<div class="pd-hero__main" markdown>

# KuraStore

<p class="pd-hero__text">Player data that keeps what players own</p>

<p class="pd-hero__tagline">A data library for Roblox games. Coins, items and purchases are saved, never lost and never duplicated, even when servers fail.</p>

[Get started](getting-started.md){ .md-button .md-button--primary } [Cheat sheet](cheat-sheet.md){ .md-button } [GitHub](https://github.com/rbx-dev-tools/rbx-kura){ .md-button }

</div>
<div class="pd-hero__image" markdown>

![](assets/logo.svg)

</div>
</div>

<div class="grid cards pd-features" markdown>

-   :material-shield-half-full:{ .pd-features__icon .pd-features__icon--blue }

    __Never loses or duplicates__

    Coins, items and purchases survive crashes, teleports and outages. A server that lost a player stops handing out value before it can copy it.

-   :material-lightning-bolt:{ .pd-features__icon .pd-features__icon--orange }

    __Plain synchronous code__

    Read and update a player's data in memory, with no yield and no callback to wait for. Saving happens in the background.

-   :material-puzzle:{ .pd-features__icon .pd-features__icon--green }

    __Receipts, gifts and trades__

    Developer product receipts, gifts between players, trades and guild banks are optional modules. Turn on only what your game needs.

-   :material-flask:{ .pd-features__icon .pd-features__icon--teal }

    __Tested against real failures__

    Every promise is tested against what Roblox servers really meet, failed writes, throttling, frozen servers and outages, and on live servers.

</div>

<div class="pd-home-body" markdown>

## A saved value in a few lines

<!-- example: home/savedValue -->
```luau
local store = Kura.createStore({ storeName = "mygame" })

local coins = store.slice({ key = "coins", default = { balance = 0 } })

local earn = coins.operation({
    name = "Coins.earn",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})

store.loadAsync(player.UserId) -- in a game, `bindPlayersAsync` loads each player who joins
local result = store.apply(player.UserId, earn, 10) -- { ok = true, data = { balance = 10 } }
```

After the next save, a few seconds later, the player's data store key holds:

```json
{ "data": { "coins": { "balance": 10 } } }
```

The [getting started](getting-started.md) page builds a whole game from here, one step at a time, after [Installation](installation.md). The [cheat sheet](cheat-sheet.md) lists the calls a game uses most.

## The smallest complete game

A server Script: each player is loaded when they join, sees their coins on the leaderboard, earns 10 a minute, and spends 50 at the shop's prompt, refused when they have too few. A spec runs it, and fails if it grows.

<!-- example: home/smallestGame -->
```luau
local Players = game:GetService("Players")
local Kura = require(game.ServerStorage.Packages.Kura)

local store = Kura.createStore({ storeName = "mygame" })
local coins = store.slice({ key = "coins", default = 0 })
local add = coins.operation({
    name = "Coins.add",
    run = function(balance, amount: number) -- nil refuses: nothing changes
        return if balance + amount >= 0 then balance + amount else nil, nil
    end,
})

Kura.bindPlayersAsync(store) -- loads each player who joins, saves when they leave
coins.observe(function(userId, balance) -- each loaded player, then each change
    local player = Players:GetPlayerByUserId(userId)
    local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
    stats.Name, stats.Parent = "leaderstats", player
    local shown = stats:FindFirstChild("Coins") or Instance.new("IntValue")
    shown.Name, shown.Value, shown.Parent = "Coins", balance, stats
end)

workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
    store.apply(player.UserId, add, -50) -- refused while the player has less than 50
end)
while task.wait(60) do
    for _, player in Players:GetPlayers() do
        store.apply(player.UserId, add, 10)
    end
end
```

**Status:** version {{ kura.version }}, before 1.0. The API is the one these pages show; no game with live players runs on it yet, so start with a game in development.

</div>
