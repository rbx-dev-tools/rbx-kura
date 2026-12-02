---
layout: home

hero:
  name: rbx-playerdata
  text: Player data that keeps what players own
  tagline: A data library for Roblox games. Coins, items and purchases are saved, never lost and never duplicated, even when servers fail.
  image:
    src: /logo.svg
    alt: rbx-playerdata
  actions:
    - theme: brand
      text: Get started
      link: /getting-started
    - theme: alt
      text: Recipes
      link: /guides/recipes
    - theme: alt
      text: GitHub
      link: https://github.com/rbx-dev-tools/rbx-playerdata

features:
  - icon: 🛡️
    title: Never loses or duplicates
    details: Coins, items and purchases survive crashes, teleports and outages. A server that lost a player stops handing out value before it can copy it.
  - icon: ⚡
    title: Plain synchronous code
    details: Read and update a player's data in memory, with no yield and no callback to wait for. Saving happens in the background.
  - icon: 🧩
    title: Receipts, gifts and trades
    details: Developer product receipts, gifts between players and trades are optional modules. Turn on only what your game needs.
  - icon: 🧪
    title: Tested against real failures
    details: Every promise is tested against what Roblox servers really meet, failed writes, throttling, frozen servers and outages, and on live servers.
---

<div class="home-body">

## A saved value in a few lines

```luau
local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })

local coins = playerData.slice({ key = "coins", default = { balance = 0 } })

local earn = coins.operation({
    name = "Coins.earn",
    run = function(data, amount: number)
        return { balance = data.balance + amount }, nil
    end,
})

playerData.apply(player.UserId, earn, 10)
```

The [getting started](/getting-started) page builds a whole game from here, one step at a time.

**Status:** version 0.1.0, before 1.0. The API is the one these pages show; no game with live players runs on it yet, so start with a game in development.

</div>
