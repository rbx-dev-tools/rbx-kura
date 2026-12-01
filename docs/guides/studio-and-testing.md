# Studio and testing

Studio is where a bug of your game should show. Lune specs are where you test what Studio cannot make happen: a save that fails, an outage, a crashed server.

## Studio setup

A Studio session uses real data stores, and needs two things.

1. **API access.** In the experience: Game Settings, Security, *Enable Studio Access to API Services*.
2. **A universe.** A place file built by Rojo and opened from disk has none. Publish the place once, or, in the edit session before you press Play, give it the ids of a published experience in the command bar: `game:SetUniverseId(1234567890)` then `game:SetPlaceId(1234567890)`, with your own ids.

Without them every data store call raises. Roblox's errors, as measured in Studio, read `502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed.` for a read and `403: Cannot write to DataStore from studio if API access is not enabled.` for a write. The library meets the first one with **one probing read** when the instance starts in Studio, and then keeps the records of the server in **memory stores** until it stops, with one warning that names the cause (`playerData.storage()` answers `"memory"`). A throttle or an outage is no such cause: those keep the data stores, and a load that cannot reach them answers `Timeout` after 90 seconds, as on a live server. Memory stores keep nothing between two sessions: turn API access on when a test needs data that lasts, or set `storage = "roblox"` to have no fallback at all ([Options](../reference/options.md#storage)).

The server script is the same as in production. It is the one file that touches the engine:

<!-- example: studio/serverScript -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local PlayerData = require(ServerStorage.PlayerData)
local declareCoins = require(ServerStorage.Game.declareCoins)

local services = PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, warn = warn })
local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
declareCoins(playerData) -- every slice, operation and module, before any player is loaded

PlayerData.bindPlayers(playerData, services, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})
```

## What Studio does differently

- **Studio never touches production data.** The stores are named for the environment `studio` (`mygame.player.studio.v1`), and asking for `production` there raises `Studio never touches the production stores: give another environment, or none`.
- **A new profile starts with the `studio` value** of each slice that gives one (`studio = { balance = 10000 }`), instead of `default`. A record that exists keeps its data: [reset it](recipes.md#reset-a-player-in-studio) to start over.
- **Every development check is on**, whatever the options say ([options](../reference/options.md#forced-in-studio-and-tests)):

| Check | What it catches | What you see |
|---|---|---|
| `freezeValues` | A change in place of a value the library gave you, which would be lost. | `attempt to modify a readonly table`, at your line. |
| `doubleRun` | An operation or an edit that reads a clock, a random number or outside state. | The call raises `... is not pure: two runs on the same input differ in ...`. |
| `replayCheck` | A write that does not give the same value when run again at the save, or a change made outside the library. | An error in the output at the save; the save goes on. |
| `detectYields` | A wait inside a function the library calls. | The call answers `Yielded`, and the output shows the stack. |
| `validateEveryWrite` | A value or a codec that gives a form a data store refuses. | The edit answers `Invalid`, with the path of what is wrong. |
| `strictUpdates` | A plain `update` that takes value away. | The call raises `... value leaves through an operation`. |

- A write in copy mode that takes more than about 1 ms warns once per slice, and names the mode that costs less.

Errors the library reports start with `[playerdata]` in the output.

## Test players in Studio

A local server test with several players names them with negative user ids (-1, -2, ...). The library accepts them in the `studio` environment only, under keys `u-1`, `u-2`, ...; anywhere else a negative user id is refused. **Play** uses your own account and id.

In those runs, a solo playtest teleported to another place of the experience, and a local multiplayer test refused to teleport.

## Test your game in Lune

The library ships its simulated services in an entry the game's own code never loads. A memory world is one experience: data stores in memory, any number of servers over them, and a clock that moves only when you say so.

<!-- example: studio/memoryWorld -->
```luau
local PlayerData = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../src/server/declareCoins")

local USER = 1234567890
local world = Testing.createMemoryWorld()

local function startServer(jobId: string)
    local playerData = PlayerData.createPlayerData(world.server(jobId), { game = "mygame", dataVersion = 1 })
    return playerData, declareCoins(playerData)
end

local a, game = startServer("server-a")
assert(a.loadAsync(USER).ok, "loaded")
assert(a.apply(USER, game.earn, 100).ok, "earned")
local key = a.nameOf(USER).key

-- A save that lands and then raises: its outcome is unknown, and value cannot move.
world.failNext("UpdateAsync", key, "after")
assert(a.saveAsync(USER) == "Unknown", "unknown outcome")
assert(not a.canMoveValue(USER), "value waits")
assert(not a.apply(USER, game.spend, 10).ok, "no spending")
assert(a.saveAsync(USER) == "Saved", "the next save settles it")

-- An outage: the player keeps playing. Then it ends, and value moves again.
world.setOutage(true)
world.advance(60)
assert(a.apply(USER, game.earn, 1).ok, "gains go on")
assert(not a.canMoveValue(USER), "value waits")
world.setOutage(false)
world.advance(30)
assert(a.canMoveValue(USER), "value moves again")

-- A crash: the next server takes the record once the first stayed still for a whole lease.
world.stop("server-a")
local b, again = startServer("server-b")
local loaded = false
coroutine.wrap(function() -- this load waits, so it runs in a thread of its own
    loaded = b.loadAsync(USER).ok
end)()
world.advance(60)
assert(loaded, "taken over")
local held = b.read(USER, again.coins)
assert(held ~= nil and held.balance == 101, "nothing saved was lost")
assert(#world.failures == 0, table.concat(world.failures, "\n"))
```

Put such a file next to your sources and run it with `lune run`. The library ships no test runner; use yours.

| Call on the world | What it does |
|---|---|
| `server(jobId)` | The services of one more server, over the same stores and clock. |
| `advance(seconds)` | Moves the clocks, and runs everything that became due on the way. |
| `failNext(op, key, when)` | The next `"UpdateAsync"` or `"GetAsync"` of a key fails once: `"before"` writes nothing, `"after"` writes and then raises. |
| `setOutage(down)` | While set, every call of every server fails. |
| `stop(jobId)` | The server crashes: nothing of it that waits runs again. |
| `freeze(jobId)`, `thaw(jobId)` | The server's threads are held while the clocks go on, then resume. |
| `close(jobId)` | Runs the `BindToClose` callbacks of a server. |
| `stored(store, key)`, `put(store, key, value)` | Reads or writes a key as a tool would. |
| `warnings`, `failures`, `counts`, `logs` | What the servers reported. |

What to know when writing them:

- Every development check is on, as in Studio.
- A call answers at once. A call that must wait (the load of a record another server holds, `await`) runs in a thread of its own, and ends during an `advance`.
- A mistake your game makes in a listener or an operation goes to `world.failures`: end a test by checking it is empty.
- The world has no request budget, no read cache and no jitter. A passing test says nothing about those; the library's own [bench](../bench.md) does.

## Check the declarations

`Testing.checkDeclarations(declare)` runs the declarations of your whole game on a test instance and raises on a collision, naming both declarations with their file and line. It fails your checks before Studio opens.

<!-- example: studio/declarations -->
```luau
local PlayerData = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../src/server/declareCoins")

-- Raises on the first collision: two slices with one key, two operations with one name, a slice
-- named like a zone of a module.
Testing.checkDeclarations(function(playerData)
    PlayerData.createReceipts(playerData)
    PlayerData.createInbox(playerData)
    declareCoins(playerData)
end)
```

A collision reads like these:

```text
the slice "coins" is declared twice: at src/server/coins.luau:12 and at src/server/shop.luau:8
the slice "inbox" at src/server/mail.luau:4 is named like the zone "inbox" of the module inbox (src/modules/inbox)
```
