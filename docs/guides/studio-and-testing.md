# Testing and resetting

The quickest test setup: a store that keeps its data in memory.

<!-- example: studio/memoryPlay -->
```luau
-- Every Play starts from the defaults, and nothing is written to Roblox's data stores.
local store = Kura.createStore({ storeName = "mygame", storage = "memory" })
local coins = store.slice({ key = "coins", default = { balance = 0 } })
```

Press Play, earn coins, stop, press Play again: the coins are back to 0. Nothing ever reaches Roblox's data stores. It is for Studio only: a live server refuses it (`createStore` raises), so publish with `storage = if RunService:IsStudio() then "memory" else "auto"`, or without the option. This page shows where test data goes, how to start over, what Studio checks for you, and how to test your game in Lune, where you can make a save fail, the data stores go down or a server crash.

## Where your test data lives

The `storage` option of `createStore` says where the data of a test goes. It applies in Studio and in tests; a live server always uses Roblox's data stores, and refuses `"memory"` and `"readOnly"`.

| `storage` | Where the data is | Use it for |
|---|---|---|
| `"auto"` (the default) | Roblox's data stores; memory when Studio has no API access | Most work |
| `"memory"` | In memory, gone when the session stops: **every Play starts from the defaults** | A quick test, a new feature, a fresh player every time |
| `"readOnly"` | The real saved data, read from Roblox; **nothing is ever written** | Playing with a real player's data to reproduce a bug, without changing it |
| `"roblox"` | Roblox's data stores, with no fallback to memory | A test that must fail loudly when API access is off |

With `"readOnly"`, a player another server is playing loads at once, and every change you make is kept in memory and dropped at the end.

Keep Studio data apart from the live game's by giving Studio its own store name, and use `freshOnJoin` on a test place where every player should start from the defaults:

<!-- example: studio/testStore -->
```luau
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)

local TEST_PLACE_ID = 1234567890 -- the id of your test place

local store = Kura.createStore({
    -- Studio keeps its own data, apart from the live game's.
    storeName = if RunService:IsStudio() then "mygame-studio" else "mygame",
    -- On the test place, every player who joins starts from the defaults; teleports between
    -- the game's places keep what they did.
    freshOnJoin = game.PlaceId == TEST_PLACE_ID,
})
```

A join with `freshOnJoin` on:

=== "Stored before the join"

    ```json
    { "data": { "coins": { "balance": 50 } }, "meta": {} }
    ```

=== "Stored after the first save"

    ```json
    { "data": { "coins": { "balance": 0 } }, "meta": { "fresh": { "visit": "the id of this session" } } }
    ```

`store.info(player.UserId).cleared` is `true` for that session, and the output logs it. `meta.fresh` names the visit, so a teleport to another place of the game keeps what the player did since.

`freshOnJoin` clears a player's data when they **join** the place where it is on, and keeps what they do across **teleports** between the game's servers, so a test of a multi-place flow starts fresh once and then behaves like the live game. It clears the data in the store the place uses: if your test place shares the store of the live game, as in this example, a tester who joins it loses their live progress (Roblox's version history of the key still holds it). Give the test place its own store name when that matters. Purchases granted and gifts on their way are not data of a slice and are never cleared. Details: [Options](../reference/options.md#freshonjoin).

## Starting over

| You want to | Do |
|---|---|
| Reset **every** player, before release | Change `storeName`. A new name is a new, empty data store; the old one stays as it was. If you named derived stores yourself (`storeNames`), change those names too: they do not follow `storeName`. |
| Reset **one** player in Studio | [Reset a player in Studio](#reset-a-player-in-studio) |
| Reset or erase **one** player in a live game (support, a deletion request) | [Reset or erase a player](support-tools.md#reset-or-erase-a-player) |
| Start from the defaults at every Play | `storage = "memory"` |
| Start from the defaults at every join of a test place | `freshOnJoin` |

After release, a store name is never changed again: a new name starts every player from the defaults, and the old records stay where they were. Change the shape of the data with a [migration](migrations.md) instead.

### Reset a player in Studio

Stop the playtest, then in the command bar (the session needs [a universe](#studio-setup)):

<!-- example: recipes/resetStudioPlayer -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

-- The same `storeName` as your `createStore` in Studio. The last argument says "this is
-- Studio", which lets the negative ids of a local playtest name a key.
local name = Kura.buildName(
    { storeName = "mygame-studio" },
    "player",
    { kind = "player", userId = 1234567890 },
    true
)
game:GetService("DataStoreService"):GetDataStore(name.store):RemoveAsync(name.key)
print("reset", name.store, name.key)
```

The next load finds no record and starts from the default of each slice. To reset everyone at once, change `storeName`.

## Studio setup

A Studio session uses real data stores, and needs two things.

1. **API access.** In the experience: Game Settings, Security, *Enable Studio Access to API Services*.
2. **A universe.** A place file built by Rojo and opened from disk has none. Publish the place once, or, in the edit session before you press Play, give it the ids of a published experience in the command bar: `game:SetUniverseId(1234567890)` then `game:SetPlaceId(1234567890)`, with your own ids.

Without them every data store call raises (`Studio access to APIs is not allowed`). The library notices with one read when the store starts in Studio, then keeps the data of the session in memory, with one warning in the output (`store.storage()` answers `"memory"`). A throttle or an outage does not switch to memory: a load that cannot reach the data stores answers `Timeout` after 90 seconds, as on a live server.

The server script is the same as in production. It hands the library nothing of the engine: on Roblox the library finds `game`, `task` and the rest itself.

<!-- example: studio/serverScript -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)
local declareCoins = require(ServerStorage.Game.declareCoins)

local store = Kura.createStore({ storeName = "mygame" })
declareCoins(store) -- every slice, operation and module, before any player is loaded

Kura.bindPlayersAsync(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})
```

### Read a record in Studio

<!-- example: recipes/readStudioRecord -->
```luau
local Kura = require(game:GetService("ServerStorage").Packages.Kura)

-- A place file opened from disk has no universe: give the session the ids of your experience.
game:SetUniverseId(1234567890)
game:SetPlaceId(1234567890)

local name = Kura.buildName({ storeName = "mygame" }, "player", { kind = "player", userId = 1234567890 }, true)
local record = game:GetService("DataStoreService"):GetDataStore(name.store):GetAsync(name.key)
-- { format = 2, data = { coins = ..., ... }, meta = { owner = ..., ... } }, or nil
print(name.store, name.key, game:GetService("HttpService"):JSONEncode(record))
```

It reads the record as it is stored: what each serializer encodes, with the `meta` fields of the library. A read may be served from the cache for a few seconds.

## What Studio does differently

- **Studio uses the store you name.** The library adds no suffix in Studio: name another store there to keep the data apart, as above.
- **A new player starts with `default`**, as anywhere. To start richer in Studio, pick the default there: `default = if RunService:IsStudio() then { balance = 10000 } else { balance = 0 }`. A player who has data keeps it: [reset them](#reset-a-player-in-studio) to start over.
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

A local server test with several players names them with negative user ids (-1, -2, ...). The library accepts them in the `studio` environment only, under keys `u-1`, `u-2`, ...; anywhere else a negative user id is refused. A gift or a transfer to another test player follows the same rule, so check in your handlers that an id is a whole number, not that it is positive. **Play** uses your own account and id.

In those runs, a solo playtest teleported to another place of the experience, and a local multiplayer test refused to teleport.

## Test your game in Lune

The library ships its simulated services in an entry the game's own code never loads. A memory world is one experience: data stores in memory, any number of servers over them, and a clock that moves only when you say so.

Lune has no Roblox engine, so every instance a spec makes is given the services of one server of the world, `services = world.server("server-a")`. An instance made without them raises ``no Roblox engine here: pass `services` ``.

The test requires the module your server Script requires. Here it is whole:

<!-- example: studio/declareCoins -->
```luau
-- src/server/declareCoins.luau
local Kura = require("../../roblox_packages/Kura")

type Coins = { balance: number }

return function(store: Kura.Store)
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): (Coins?, string?)
            if not (price > 0) or data.balance < price then
                return nil, "NotEnough"
            end
            data.balance -= price
            return data, nil
        end,
    })
    return { coins = coins, earn = earn, spend = spend }
end
```

Lune has no `game`: a module that calls `game:GetService` fails there (`attempt to index nil with 'GetService'`). Keep engine calls in your Script, and hand a module what it needs as an argument (`return function(store, marketplace)`); the test passes a table with the same functions.

And the test, `tests/coins.luau`:

<!-- example: studio/memoryWorld -->
```luau
local Kura = require("../roblox_packages/Kura")
local declareCoins = require("../src/server/declareCoins")
local Testing = Kura.loadTesting()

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
- A call answers at once. A call that must wait (the load of a record another server holds, `awaitAsync`) runs in a thread of its own, and ends during an `advance`.
- A mistake your game makes in a listener or an operation goes to `world.failures`: end a test by checking it is empty.
- The world has no request budget, no read cache and no jitter. A passing test says nothing about those; the library's own fault-injection bench does ([Internals](../internals.md)).

### Test your player loader

Each server of the world has players. Give its services to the instance, which `bindPlayersAsync` uses, and make players join and leave: the loads, saves and releases run as on a live server, and `kicks` tells who was sent away and why.

<!-- example: studio/players -->
```luau
local Kura = require("../roblox_packages/Kura")
local declareCoins = require("../src/server/declareCoins")
local Testing = Kura.loadTesting()

local USER = 1234567890
local world = Testing.createMemoryWorld()
local services = world.server("server-a") -- its players port is `world.players("server-a")`
local store = Kura.createStore({ services = services, storeName = "mygame" })
local game = declareCoins(store)
Kura.bindPlayersAsync(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

local players = world.players("server-a")
players.join(USER) -- PlayerAdded: bindPlayersAsync loads the profile
assert(store.forPlayer({ UserId = USER }).apply(game.earn, 25).ok, "earned")
players.leave(USER) -- PlayerRemoving: bindPlayersAsync saves and releases it
assert(store.sessionOf(USER) == nil, "released")

-- The same player on another server finds what the first one saved.
local servicesB = world.server("server-b")
local b = Kura.createStore({ services = servicesB, storeName = "mygame" })
local again = declareCoins(b)
Kura.bindPlayersAsync(b, { loadFailed = "Rejoin.", sessionLost = "Moved." })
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
luau-lsp analyze --platform=standard --definitions=@robloxGlobals=vendor/rbx-kura/.lune/definitions/robloxGlobals.d.luau ...
```

It declares those five globals only, `unknown` but `warn`, so a script of the game that calls the engine in Lune (`game:GetService(...)`) is still an error of the analysis. Never add it beside the Roblox definitions: it would replace their types of these globals.

### Check that an old record still loads

Keep one stored record of the previous version of your game in your tests, and check that the version you are about to publish loads it. It is the game's twin of the golden records the library keeps for itself: a field added inside a nested table without `reconcile` or a step then fails your tests as `MissingField`, not a player's load.

<!-- example: studio/oldRecord -->
```luau
local Kura = require("../roblox_packages/Kura")
local declareCoins = require("../src/server/declareCoins")
local Testing = Kura.loadTesting()

local USER = 1234567890

-- Copied from a record the previous version saved, and never edited again.
local OLD_RECORD = {
    format = 2,
    data = { coins = { balance = 250 } },
    meta = { owner = { epoch = 1, renewCount = 0 } },
}

local world = Testing.createMemoryWorld()
local store = Kura.createStore({ services = world.server("server-a"), storeName = "mygame" })
local game = declareCoins(store) -- the declarations of the version you are about to publish
local name = store.nameOf(USER)
world.put(name.store, name.key, OLD_RECORD)

local loaded = store.loadAsync(USER)
assert(loaded.ok, if loaded.ok then "" else `{loaded.reason}: {tostring(loaded.detail)}`)
local held = store.read(USER, game.coins)
assert(held ~= nil and held.balance == 250, "the old data is there")
assert(#world.failures == 0, table.concat(world.failures, "\n"))
```

Take the record from [a read in Studio](#read-a-record-in-studio) or from `world.stored(store, key)` in a test of the previous version. For every sample of every past version of each slice, use [the snapshot test](#snapshots-and-past-records).

## Check the declarations

`Testing.checkDeclarations(declare)` runs the declarations of your whole game on a test instance and raises on a collision, naming both declarations with their file and line. It fails your checks before Studio opens.

<!-- example: studio/declarations -->
```luau
local Inbox = require("../roblox_packages/Inbox")
local Kura = require("../roblox_packages/Kura")
local Receipts = require("../roblox_packages/Receipts")
local declareCoins = require("../src/server/declareCoins")
local Testing = Kura.loadTesting()

-- Raises on the first collision: two slices with one key, two operations with one name, a slice
-- named like a zone of a module.
Testing.checkDeclarations(function(store)
    Receipts.create(store)
    Inbox.create(store)
    declareCoins(store)
end)
```

A collision reads like these:

```text
the slice "coins" is declared twice: at src/server/coins.luau:12 and at src/server/shop.luau:8
the slice "inbox" at src/server/mail.luau:4 is named like the zone "inbox" of the module inbox (modules/inbox)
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
local Kura = require("../roblox_packages/Kura")
local declareCoins = require("../src/server/declareCoins")
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Testing = Kura.loadTesting()

local SNAPSHOTS = "snapshots"

-- Every slice of the game, as its servers declare them.
local function declareAll(store: Kura.Store)
    declareCoins(store)
end

-- The library touches no file itself: it is handed these.
local files: Kura.SnapshotFiles = {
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
local json: Kura.SnapshotJson = {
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
the snapshot test failed:
home entry 2 does not give back serializer2.json, sample 2, at [1]: 10 then 5: an entry was edited, or two entries were swapped
checkMigrations failed:
snapshots/coins/v0.json, sample 2: the load is refused (MigrationFailed): slice "coins" step 1: src/server/coins:14: no such coins
(the stack of the step follows)
```

They run in your specs and CI, never at a Studio Play, where they would slow every start to find
nothing a spec does not find first.
