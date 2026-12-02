# Studio and testing

Studio is where a bug of your game should show. Lune specs are where you test what Studio cannot make happen: a save that fails, an outage, a crashed server.

## Studio setup

A Studio session uses real data stores, and needs two things.

1. **API access.** In the experience: Game Settings, Security, *Enable Studio Access to API Services*.
2. **A universe.** A place file built by Rojo and opened from disk has none. Publish the place once, or, in the edit session before you press Play, give it the ids of a published experience in the command bar: `game:SetUniverseId(1234567890)` then `game:SetPlaceId(1234567890)`, with your own ids.

Without them every data store call raises. Roblox's errors, as measured in Studio, read `502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed.` for a read and `403: Cannot write to DataStore from studio if API access is not enabled.` for a write. The library meets the first one with **one probing read** when the instance starts in Studio, and then keeps the records of the server in **memory stores** until it stops, with one warning that names the cause (`store.storage()` answers `"memory"`). A throttle or an outage is no such cause: those keep the data stores, and a load that cannot reach them answers `Timeout` after 90 seconds, as on a live server. Memory stores keep nothing between two sessions, so every Play starts from the defaults: turn API access on when a test needs data that lasts, or set `storage = "roblox"` to have no fallback at all. To play on the real records without changing them, set `storage = "readOnly"`: they are loaded from Roblox, a record a live server holds loads at once, and nothing is ever written ([Options](../reference/options.md#storage)).

The server script is the same as in production. It hands the library nothing of the engine: on Roblox the library finds `game`, `task` and the rest itself.

<!-- example: studio/serverScript -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Kura)
local declareCoins = require(ServerStorage.Game.declareCoins)

local store = Kura.createStore({ storeName = "mygame" })
declareCoins(store) -- every slice, operation and module, before any player is loaded

Kura.bindPlayers(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})
```

## What Studio does differently

- **Studio uses the store you name.** The library adds no suffix in Studio: a game that keeps its Studio data apart names another store there, `storeName = if RunService:IsStudio() then "mygame-studio" else "mygame"`. To read the live records without writing them, set `storage = "readOnly"` ([Options](../reference/options.md#storage)).- **A new profile starts with the `studio` value** of each slice that gives one (`studio = { balance = 10000 }`), instead of `default`. A record that exists keeps its data: [reset it](recipes.md#reset-a-player-in-studio) to start over.
- **Every development check is on**, whatever the options say ([options](../reference/options.md#forced-in-studio-and-tests)):

| Check | What it catches | What you see |
|---|---|---|
| `freezeValues` | A change in place of a value the library gave you, which would be lost. | `attempt to modify a readonly table`, at your line. |
| `doubleRun` | An operation or an edit that reads a clock, a random number or outside state. | The call raises `... is not pure: two runs on the same input differ in ...`. |
| `replayCheck` | A write that does not give the same value when run again at the save, or a change made outside the library. | An error in the output at the save; the save goes on. |
| `detectYields` | A wait inside a function the library calls. | The call answers `Yielded`, and the output shows the stack. |
| `validateEveryWrite` | A value or a serializer that gives a form a data store refuses. | The edit answers `Invalid`, with the path of what is wrong. |
| `strictUpdates` | A plain `update` that takes value away. | The call raises `... value leaves through an operation`. |

- A write in copy mode that takes more than about 1 ms warns once per slice, and names the mode that costs less.

Errors the library reports start with `[kura]` in the output.

## Test players in Studio

A local server test with several players names them with negative user ids (-1, -2, ...). The library accepts them in the `studio` environment only, under keys `u-1`, `u-2`, ...; anywhere else a negative user id is refused. **Play** uses your own account and id.

In those runs, a solo playtest teleported to another place of the experience, and a local multiplayer test refused to teleport.

## Test your game in Lune

The library ships its simulated services in an entry the game's own code never loads. A memory world is one experience: data stores in memory, any number of servers over them, and a clock that moves only when you say so.

Lune has no Roblox engine, so every instance a spec makes is given the services of one server of the world, `services = world.server("server-a")`. An instance made without them raises ``no Roblox engine here: pass `services` ``.

<!-- example: studio/memoryWorld -->
```luau
local Kura = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../src/server/declareCoins")

local USER = 1234567890
local world = Testing.createMemoryWorld()

local function startServer(jobId: string)
    local store = Kura.createStore({ services = world.server(jobId), storeName = "mygame" })
    return store, declareCoins(store)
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
| (versions) | Each key keeps its versions as Roblox does, one per UTC hour of the world's clock and one for a removal, so `listVersionsAsync` and `restoreAsync` run in a spec; `failNext` takes `"ListVersionsAsync"` and `"GetVersionAtTimeAsync"` too. |
| `players(jobId)` | The players of a server, which its services carry: `join(userId)` and `leave(userId)` stand for `PlayerAdded` and `PlayerRemoving`, `failTeleport(userId, result?)` for `TeleportInitFailed`, and `kicks` lists who was sent away. |
| `warnings`, `failures`, `counts`, `logs` | What the servers reported. |

What to know when writing them:

- Every development check is on, as in Studio.
- A call answers at once. A call that must wait (the load of a record another server holds, `await`) runs in a thread of its own, and ends during an `advance`.
- A mistake your game makes in a listener or an operation goes to `world.failures`: end a test by checking it is empty.
- The world has no request budget, no read cache and no jitter. A passing test says nothing about those; the library's own [bench](../bench.md) does.

### Test your player loader

Each server of the world has players. Give its services to the instance, which `bindPlayers` uses, and make players join and leave: the loads, saves and releases run as on a live server, and `kicks` tells who was sent away and why.

<!-- example: studio/players -->
```luau
local Kura = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../src/server/declareCoins")

local USER = 1234567890
local world = Testing.createMemoryWorld()
local services = world.server("server-a") -- its players port is `world.players("server-a")`
local store = Kura.createStore({ services = services, storeName = "mygame" })
local game = declareCoins(store)
Kura.bindPlayers(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

local players = world.players("server-a")
players.join(USER) -- PlayerAdded: bindPlayers loads the profile
assert(store.forPlayer({ UserId = USER }).apply(game.earn, 25).ok, "earned")
players.leave(USER) -- PlayerRemoving: bindPlayers saves and releases it
assert(store.sessionOf(USER) == nil, "released")

-- The same player on another server finds what the first one saved.
local servicesB = world.server("server-b")
local b = Kura.createStore({ services = servicesB, storeName = "mygame" })
local again = declareCoins(b)
Kura.bindPlayers(b, { loadFailed = "Rejoin.", sessionLost = "Moved." })
world.players("server-b").join(USER)
local held = b.read(USER, again.coins)
assert(held ~= nil and held.balance == 25, "saved at the departure")
assert(#players.kicks == 0, table.concat(players.kicks, "\n"))
assert(#world.failures == 0, table.concat(world.failures, "\n"))
```

### Analyse the library in Lune

A game that analyses its code with luau-lsp in Roblox mode (the Roblox definitions) analyses the library as it is, and adds nothing.

A game whose specs analyse on the standard platform with the Lune definitions, as this repository does, meets one file that names Roblox globals: `src/core/services/findRobloxEngine.luau` reads `game`, `task`, `Instance`, `Enum` and `warn`, which that platform does not know. Give luau-lsp the small definitions file the library ships for it, next to its other flags:

```text
luau-lsp analyze --platform=standard --definitions=@robloxGlobals=vendor/rbx-playerdata/.lune/definitions/robloxGlobals.d.luau ...
```

It declares those five globals only, `unknown` but `warn`, so a script of the game that calls the engine in Lune (`game:GetService(...)`) is still an error of the analysis. Never add it beside the Roblox definitions: it would replace their types of these globals.

## Check the declarations

`Testing.checkDeclarations(declare)` runs the declarations of your whole game on a test instance and raises on a collision, naming both declarations with their file and line. It fails your checks before Studio opens.

<!-- example: studio/declarations -->
```luau
local Kura = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../src/server/declareCoins")

-- Raises on the first collision: two slices with one key, two operations with one name, a slice
-- named like a zone of a module.
Testing.checkDeclarations(function(store)
    Kura.createReceipts(store)
    Kura.createInbox(store)
    declareCoins(store)
end)
```

A collision reads like these:

```text
the slice "coins" is declared twice: at src/server/coins.luau:12 and at src/server/shop.luau:8
the slice "inbox" at src/server/mail.luau:4 is named like the zone "inbox" of the module inbox (src/modules/inbox)
```

## Snapshots and past records

Once your game is released, every record a build ever saved must still load in the next one. Two
functions of the testing entry check it from your Lune specs and your CI, before a build ships:

- `Testing.snapshot(options)` keeps, in your repository, the stored form of a few samples of every
  slice: `snapshots/<slice>/serializer<n>.json` for each entry of its serializer list, and
  `snapshots/<slice>/v<m>.json` at each migration version, with the versions of the other slices
  at that time. The samples are the default, the studio value, then the `samples` you give, in that
  order ("sample 1" in a message is the default). At every run, each kept `serializer<n>.json` must
  decode with entry n and encode back into the same form, and the newest entry must encode today's
  samples into what its file keeps: an entry edited, removed or swapped fails, naming the slice,
  the entry, the sample and the first difference. A kept `v<m>.json` above the migration list is a
  step that was removed.
- `Testing.checkMigrations(options)` loads every kept sample of every past version in the current
  build, as a real load does: the serializer entry of its version, then the missing steps and moves.
  It fails when the load is refused (a step raises, the slice's `validate` refuses the result) or
  when a slice of the result does not survive a save and a load, and it names the file and the
  sample. A move added after its source had already dropped what it reads is reported with both
  files. It also loads a new player, from the defaults and from the studio values.

The library touches no file: you hand in the functions that read, write and list files, and your
JSON encoder. A buffer in a stored form (`serializers.bytes`, `serializers.compact`) is kept as
`{ "$buffer": "<base64>" }`.

<!-- example: studio/snapshots -->
```luau
local Kura = require("../vendor/rbx-playerdata/src")
local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../src/server/declareCoins")
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local SNAPSHOTS = "snapshots"

-- Every slice of the game, as its servers declare them.
local function declareAll(store: Kura.Store)
    declareCoins(store)
end

-- The library touches no file itself: it is handed these.
local files: Testing.SnapshotFiles = {
    read = function(path: string): string?
        return if fs.isFile(path) then fs.readFile(path) else nil
    end,
    write = function(path: string, contents: string)
        local folder = string.match(path, "^(.*)/[^/]*$")
        if folder ~= nil and not fs.isDir(folder) then
            fs.writeDir(folder)
        end
        fs.writeFile(path, contents)
    end,
    list = function(folder: string): { string }
        return if fs.isDir(folder) then fs.readDir(folder) else {}
    end,
}
local json: Testing.Json = {
    encode = function(value: unknown): string
        return serde.encode("json", value, true)
    end,
    decode = function(text: string): unknown
        return serde.decode("json", text)
    end,
}

-- Keeps the stored form of every serializer entry and of the newest migration version of each slice.
-- On a developer's machine a missing file is written, to be committed; in CI it fails.
Testing.snapshot({
    declare = declareAll,
    folder = SNAPSHOTS,
    files = files,
    json = json,
    samples = { coins = { { balance = 250 } } },
    writeMissing = process.env.CI == nil,
})
-- Loads every kept sample, of every past version, in this build.
Testing.checkMigrations({ declare = declareAll, folder = SNAPSHOTS, files = files, json = json })
```

Missing files are written when `writeMissing` is true: run the specs once after adding a serializer entry
or a migration step, and commit the new files with the change. In CI, `writeMissing` is false, so a
change that forgot its files fails. A kept file is never written again, and the test never repairs
one: the history of what your game stored is the point. Before release, when outdated data is wiped
anyway, a deliberate change of an entry deletes its file in the same commit, where the review sees
it. Both raise once, with every failure:

```text
the snapshot test failed (S8, S9):
home entry 2 does not give back serializer2.json, sample 2, at [1]: 10 then 5: an entry was edited, or two entries were swapped
checkMigrations failed (S9):
snapshots/coins/v0.json, sample 2: the load is refused (MigrationFailed): slice "coins" step 1: src/server/coins:14: no such coins
(the stack of the step follows)
```

They run in your specs and CI, never at a Studio Play, where they would slow every start to find
nothing a spec does not find first.
