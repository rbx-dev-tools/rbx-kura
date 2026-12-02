---
template: home.html
hide:
  - navigation
  - toc
---

<div class="pd-hero" markdown>
<div class="pd-hero__main" markdown>

# rbx-playerdata

<p class="pd-hero__text">Player data that keeps what players own</p>

<p class="pd-hero__tagline">A data library for Roblox games. Coins, items and purchases are saved, never lost and never duplicated, even when servers fail.</p>

[Get started](getting-started.md){ .md-button .md-button--primary } [Recipes](guides/recipes.md){ .md-button } [GitHub](https://github.com/rbx-dev-tools/rbx-playerdata){ .md-button }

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
local playerData = PlayerData.createPlayerData({ game = "mygame", dataVersion = 1 })

local coins = playerData.slice({ key = "coins", default = { balance = 0 } })

local earn = coins.operation({
    name = "Coins.earn",
    run = function(data, amount: number)
        return { balance = data.balance + amount }, nil
    end,
})

playerData.loadAsync(player.UserId) -- in a game, `bindPlayers` loads each player who joins
playerData.apply(player.UserId, earn, 10)
```

The [getting started](getting-started.md) page builds a whole game from here, one step at a time.

**Status:** version 0.1.0, before 1.0. The API is the one these pages show; no game with live players runs on it yet, so start with a game in development.

</div>
