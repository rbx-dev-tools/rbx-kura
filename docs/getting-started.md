# Getting started

From nothing to a coins balance that is saved, read, updated and spent through a named operation. Every call on this page exists in the code today; the [API reference](reference/api.md) says which parts may still change.

!!! warning "Experimental"
    The library has not run in Roblox yet: it runs in Lune, on the bench, and on a fake engine. Try it in a test place, not in a game with players.

## Install

Nothing is published to Wally or pesde yet. To try the library, take the `src/` folder of the repository and put it in your game as a server-side module, for example as `ServerStorage.PlayerData`.

=== "Rojo, with a git submodule"

    ```sh
    git submodule add https://github.com/rbx-dev-tools/rbx-playerdata vendor/rbx-playerdata
    ```

    ```json
    {
      "ServerStorage": {
        "PlayerData": { "$path": "vendor/rbx-playerdata/src" }
      }
    }
    ```

=== "By hand"

    Download the repository and copy `src/` into your project under the name `PlayerData`, in a place only the server sees (`ServerStorage` or `ServerScriptService`).

The library is server-only. A client never writes its own data: every write goes through a server, which is what makes the guarantees possible.

## Create the instance

A game creates one instance, in one module, and every feature requires that module. The library names no Roblox global: the game hands over the engine it runs with, which is also how the same code runs in Lune tests and in the bench.

```luau
-- ServerStorage/Data/PlayerData.luau
local ServerStorage = game:GetService("ServerStorage")
local PlayerData = require(ServerStorage.PlayerData)

local services = PlayerData.createRobloxServices({
    game = game,
    task = task,
    Instance = Instance,
    warn = warn,
})

local playerData = PlayerData.createPlayerData(services, {
    game = "mygame", -- a short prefix for the store names
    dataVersion = 1, -- change it to start from empty data, before release
})

-- Load a player who arrives, release a player who leaves, and send away a player whose data
-- could not be loaded or whose session another server took.
PlayerData.bindPlayers(playerData, services, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

return playerData
```

Shutdown is handled by the instance itself: it binds to `BindToClose`, stops value from leaving, and releases every profile in parallel.

A game that wants another policy than `bindPlayers` calls `loadAsync(userId)` and `releaseAsync(session)` itself. A release takes the session a load returned, not the player, so the handler of an old visit can never release a new one.

## Teleport a player

A game that sends players to another place or server teleports through the library, so a player is never sent while their data is unsaved, and the destination finds the record free:

```luau
local result = playerData.teleportAsync(player.UserId, function()
    TeleportService:TeleportAsync(placeId, { player })
end, function()
    return player.Parent == nil -- the player left meanwhile
end)
if not result.ok then
    -- "SaveFailed", "SaveUnknown", "SendFailed"...: the player stays, with a session on this server
end
```

The library saves and releases the record in one write and calls the function only when that write is confirmed. When the teleport does not happen the player keeps a session here: the same one, or the record loaded again (`loaded` fires, and `bindPlayers` follows it). On `TeleportService.TeleportInitFailed` for a player it had sent, the game calls `loadAsync(userId)` again. Nothing of value goes in `TeleportData`.

## Declare a slice

A slice is the part of the player's record that one feature owns. All the slices of a player live in one key; a slice is declared with a key and a default, and the rest is optional.

```luau
-- Coins/CoinsSlice.luau
local playerData = require("../Data/PlayerData")

export type Coins = { balance: number }

local noCoins: Coins = { balance = 0 }

return playerData.slice({
    key = "coins",
    default = noCoins,
    -- What a new profile starts with in Studio, so testing a shop needs no grinding.
    studio = { balance = 10000 },
    -- The quantities that are value. The library measures them before and after every change,
    -- so it can tell when value leaves the record.
    totals = {
        coins = function(data: Coins): number
            return data.balance
        end,
    },
})
```

What the library does with a declaration:

- the validator is inferred from the default when the slice gives none: the same type for each field, recursively;
- fields the stored value lacks are filled from the default at load, and fields the default lacks are kept;
- slices the game does not declare (a feature that was removed, a place of the universe that does not know them) are kept untouched in the record.

A slice with nothing of value, settings for example, is just a key and a default:

```luau
local settings = playerData.slice({ key = "settings", default = { music = true, language = "en" } })
```

## Read

```luau
local coins = playerData.read(userId, CoinsSlice)
if coins == nil then
    return -- no session is held for this player: not loaded yet, or gone
end
print(coins.balance)
```

`read` never yields. It returns the value in memory, typed by the slice's handle. Values are immutable: every value handed out is deep-frozen, in Studio, in tests and on live servers alike, so a change in place raises instead of silently not being saved.

## Update

```luau
local result = playerData.update(userId, settings, function(data)
    return { music = false, language = data.language }
end)
if not result.ok then
    warn(result.reason) -- "NotLoaded", "Invalid", "TooLarge"...
end
```

`update` takes a function that returns the new value (or `nil` to change nothing). It never yields: the change is made in memory and goes out with the next save. Two updates with no wait between them go out in the same save, so an ordinary action costs no DataStore request at all.

Every result of the library has the same shape: `{ ok = true, value = ... }` or `{ ok = false, reason = "...", detail = ... }`.

!!! note "An update that lowers a total"
    A plain `update` that makes a declared total go down is refused with an error in Studio and in tests: spending coins is a [named operation](concepts/operations.md). In production the update is applied, counted and reported, so a test you missed does not break the game.

## A named operation

Anything that moves value out of a record, such as spending coins, is a named operation: a pure function of the data and its arguments, declared once with a unique name.

```luau
-- Coins/spendCoins.luau
local CoinsSlice = require("./CoinsSlice")
local playerData = require("../Data/PlayerData")

return playerData.operation({
    name = "Coins.spend",
    slice = CoinsSlice,
    category = "Shop",
    run = function(data: CoinsSlice.Coins, amount: number): (CoinsSlice.Coins?, number)
        if data.balance < amount then
            return nil, data.balance -- nil refuses, and the second value says why
        end
        return { balance = data.balance - amount }, data.balance - amount
    end,
})
```

```luau
local paid = playerData.apply(userId, spendCoins, 100)
if not paid.ok then
    if paid.reason == "Refused" then
        -- not enough coins: paid.detail is the balance the operation returned
    elseif paid.reason == "Frozen" then
        -- value cannot leave this profile right now; try again in a moment
    end
    return
end
print("new balance", paid.value)
```

`apply` never yields either. Because `Coins.spend` lowers the declared total `coins`, the library treats it as value leaving the record and checks, at the moment of the call, that this server may still let value out. You declare nothing for that: the machine measures it. See [Freeze of value](concepts/freeze.md).

To change several slices of one player at once, all or nothing (coins down, item in), give the steps to `applyAll`:

```luau
local bought = playerData.applyAll({
    playerData.step(userId, spendCoins, 100),
    playerData.step(userId, addSword, { id = "sword-00f3" }),
})
```

## Grey out the shop when value is frozen

```luau
shopButton.Active = playerData.exitsOpen(userId)

playerData.signals.exitsChanged.connect(function(id, open)
    if id == userId then
        shopButton.Active = open
    end
end)
```

## React to changes

```luau
-- Called for every loaded profile, now and later. What it returns runs when the session ends.
playerData.observe(function(userId)
    local stop = startPassiveIncome(userId)
    return stop
end)

-- Fired once per change of the slice, with the old value and the operation's name.
playerData.changed(CoinsSlice, function(userId, new, old, operation)
    CoinsChannel.send(userId, new.balance)
end)
```

The other signals (`loaded`, `saved`, `saveResolved`, `sessionLost`, `released`, `applied`) are on `playerData.signals`.

## Check the declarations before Studio opens

Two features that declare the same slice key or the same operation name, or a slice named like the zone of a module (`receipts`, `inbox`...), are refused when the instance is built. One line in a Lune spec of the game finds it before any server starts, and the error names both declarations with their file and line. It lives in the entry `testing`, which the game's own code never loads:

```luau
local Testing = require("../vendor/rbx-playerdata/src/testing")

Testing.checkDeclarations(function(playerData)
    Inventory.declare(playerData)
    Shop.declare(playerData)
end)
```

## Test your operations

The same entry gives the memory world the library's own specs run on (requirement A8): data stores in memory, as many servers as the test wants over them, and one clock that only the test moves. Nothing waits for real, so a failed save or a handover between two servers runs in no time and the same way every time.

```luau
local PlayerData = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")

local world = Testing.createMemoryWorld()
local playerData = PlayerData.createPlayerData(world.server("server-a"), {
    game = "mygame",
    dataVersion = 1,
    environment = "test",
})
Coins.declare(playerData)
playerData.loadAsync(1234567890)

-- The next write of that key lands, then its call fails: the save says it does not know.
world.failNext("UpdateAsync", playerData.nameOf(1234567890).key, "after")
assert(playerData.saveAsync(1234567890) == "Unknown")
```

| Member | What it does |
|---|---|
| `server(jobId)` | the services of one more server, to give to `createPlayerData` |
| `advance(seconds)` | moves the clock and runs what became due: retries, periodic saves, leases |
| `failNext(op, key, when)` | the next `"UpdateAsync"`, `"GetAsync"` or `"SetAsync"` on `key` fails once, `"before"` with nothing written or `"after"` the write landed |
| `setOutage(down)` | every call of every server fails while it is set |
| `stop(jobId)`, `freeze(jobId)`, `thaw(jobId)`, `close(jobId)` | a crash, a server that hangs then wakes, a shutdown |
| `stored(store, key)`, `put(store, key, value)` | what a key holds, and a write from outside, as a tool would make |
| `warnings`, `failures`, `counts`, `logs` | what the servers reported |

## Before you release: Roblox's own alerts

Set up Roblox's native alerts before anything else that watches the game (requirement X3). They need no code, and they see what the game's own reports cannot: a server that crashed or never reports, a store whose requests fail everywhere at once.

1. In the Creator Hub, open the experience, then **Configure > Alerts** ([Roblox's documentation](https://create.roblox.com/docs/production/analytics/alerts)).
2. Add a webhook: its URL, a name, and a secret, so your endpoint can tell that a request came from Roblox. **Test Response** checks that the endpoint answers.
3. Create alerts on the data store metrics the page offers (the requests and their errors, the storage used) and on the performance metrics you watch. An experience has at most 20 alerts, and creating them takes the permission "Create and configure alerts".

The counters the library reports through `report.count` (the option `count` of `createRobloxServices`) come next, sent to a collector of your own; they say which part failed, where the native alerts only say that something did. A forum thread reports that the data store dashboard and the error report do not count errors alike: set the thresholds of an alert from what its own chart shows.

## Next

- [Sessions and the lease](concepts/sessions.md): what happens when a player changes server.
- [Guarantees](guarantees.md): what the library promises, and what no Roblox library can.
- [Modules](concepts/modules.md): receipts, gifts, trades, audit and switches, when your game needs them.
