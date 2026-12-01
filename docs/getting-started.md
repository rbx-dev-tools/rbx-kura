# Getting started

From nothing to a game that saves coins and an inventory, sells a sword for coins, sells coins for Robux and lets a player gift coins to another. Ten minutes, one file. Every call on this page is the API of version 0.1.0: the example below is run by the specs of the library and analysed under both Luau type solvers at every change, so it cannot drift from the code.

!!! warning "Before 1.0"
    The core, the receipts and the gifts pass the fault-injection bench and their specs, and the core's protocol ran on live Roblox servers through Open Cloud. No game with players has run on the library yet. Start with a game in development; the [status table](https://github.com/rbx-dev-tools/rbx-playerdata#status) says what is ready and what is still hardening.

## 1. Install

Nothing is published to Wally or pesde yet. Until a package exists, take the repository as a git submodule and mount its `src/` folder with Rojo, in a place only the server sees:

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

`require(ServerStorage.PlayerData)` is then the one entry a game needs: the core, every module and the types. The library is server-only: a client never writes its own data, which is what makes the guarantees possible.

## 2. The whole game, in one file

Read it once from top to bottom; the sections after it explain each part.

```luau
-- A complete small game on rbx-playerdata: coins, an inventory of unique items, a shop, a
-- developer product and a gift. It is the example of `docs/getting-started.md`, copied there word
-- for word; its spec runs it on the memory world and `lune run completion` analyses it under both
-- type solvers, so the page never shows code that does not work.
--
-- In a game this file is a ModuleScript on the server, and `services` comes from
-- `PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })`.
local PlayerData = require("../../src")

export type Coins = { balance: number }
export type Item = { kind: string, level: number }
export type Inventory = { items: { [string]: Item } }

local SWORD_PRICE = 100
-- The id of the developer product "500 coins" (a made-up id).
local COINS_PRODUCT = 1234567890
local COINS_PER_PURCHASE = 500

local function createExampleGame(services: PlayerData.Services)
    local playerData = PlayerData.createPlayerData(services, {
        game = "example", -- a short prefix for the store names
        dataVersion = 1, -- change it to start from empty data, before release
    })
    -- The modules this game uses, created before any player is loaded.
    local receipts = PlayerData.createReceipts(playerData)
    local inbox = PlayerData.createInbox(playerData)

    -- Coins: a slice is a key and a default, and `<<Coins>>` gives it a named type. The balance is
    -- value, so it is declared as a total: the library then knows when coins leave a record.
    local coins = playerData.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        studio = { balance = 10000 }, -- what a new profile starts with in Studio
    })
    coins.total("coins", function(data)
        return data.balance
    end)

    -- The inventory: each item has an id of its own, declared as unique, so an item can never be
    -- in two records at once.
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })
    inventory.uniques(function(data)
        local held: { [string]: boolean } = {}
        for id in data.items do
            held[id] = true
        end
        return held
    end)

    -- Operations: pure functions of the data and of their arguments. `data` needs no annotation;
    -- the arguments do, and so do the results of an operation that can refuse (nil refuses).
    local earn = coins.operation({
        name = "Coins.earn",
        category = "Gameplay",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        category = "Shop",
        run = function(data, amount: number): (Coins?, number)
            if amount <= 0 or data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })
    local addItem = inventory.operation({
        name = "Inventory.add",
        category = "Shop",
        run = function(data, item: { id: string, kind: string }): (Inventory?, string)
            if data.items[item.id] ~= nil then
                return nil, "AlreadyOwned"
            end
            local items = table.clone(data.items)
            items[item.id] = { kind = item.kind, level = 1 }
            return { items = items }, item.id
        end,
    })

    -- The shop: coins down and the item in, in one call, all or nothing. Never yields.
    local function buySword(userId: number, itemId: string): PlayerData.Result<{ unknown }>
        return playerData.applyAll({
            playerData.step(userId, spend, SWORD_PRICE),
            playerData.step(userId, addItem, { id = itemId, kind = "sword" }),
        })
    end

    -- A developer product: the grant is an operation, and the purchase id is saved with it in
    -- the same write. `processReceipt` is what the game gives to MarketplaceService.ProcessReceipt.
    local purchase = coins.operation({
        name = "Coins.purchase",
        category = "Purchase",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    receipts.handle(COINS_PRODUCT, purchase, function(_receipt)
        return COINS_PER_PURCHASE
    end)

    -- A gift: a debit on the sender and a credit on the receiver, who may be on this server, on
    -- another one, or offline. Both operations are given the same arguments.
    local give = coins.operation({
        name = "Coins.give",
        category = "Gift",
        run = function(data, gift: { amount: number }): (Coins?, string?)
            if gift.amount <= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - gift.amount }, nil
        end,
    })
    local receive = coins.operation({
        name = "Coins.receive",
        category = "Gift",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })
    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })
    local function sendGift(fromUserId: number, toUserId: number, amount: number): PlayerData.Pending<nil>
        return inbox.send(fromUserId, toUserId, giftCoins, { amount = amount })
    end

    -- What the interface shows: read never yields, and nil means the player is not loaded.
    local function balanceOf(userId: number): number?
        local held = playerData.read(userId, coins)
        return if held ~= nil then held.balance else nil
    end

    -- What to tell a player whose purchase in the shop did not go through.
    local function explain(reason: PlayerData.Reason): string
        if reason == "Refused" then
            return "You cannot afford this."
        elseif reason == "NotConfirmed" or reason == "Closed" or reason == "Busy" then
            return "The shop is closed for a moment. Try again."
        elseif reason == "NotLoaded" or reason == "Releasing" or reason == "Closing" then
            return "Your data is not available right now."
        end
        return `Something went wrong ({reason}).`
    end

    return {
        playerData = playerData,
        coins = coins,
        inventory = inventory,
        earn = earn,
        buySword = buySword,
        sendGift = sendGift,
        balanceOf = balanceOf,
        explain = explain,
        processReceipt = receipts.process,
        -- Loads each player who arrives and releases each player who leaves.
        start = function(): PlayerData.Cleanup
            return PlayerData.bindPlayers(playerData, services, {
                loadFailed = "Your data could not be loaded. Please rejoin.",
                sessionLost = "You joined another server.",
            })
        end,
    }
end

return createExampleGame
```

The library names no Roblox global: the game hands over the engine it runs with. That is the only difference between this file on a server and in a test, and it is one script:

```luau
-- ServerScriptService/Main.server.luau
local MarketplaceService = game:GetService("MarketplaceService")
local ServerStorage = game:GetService("ServerStorage")
local PlayerData = require(ServerStorage.PlayerData)
local createExampleGame = require(ServerStorage.Game.exampleGame)

local services = PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
local exampleGame = createExampleGame(services)

exampleGame.start()
MarketplaceService.ProcessReceipt = function(receipt)
    return Enum.ProductPurchaseDecision[exampleGame.processReceipt(receipt)]
end
```

Shutdown needs no code: the instance binds to `BindToClose`, stops value from leaving and releases every profile in parallel.

## 3. Slices

A slice is the part of a player's record that one feature owns. All the slices of a player live in one key. `key` and `default` are enough:

```luau
local settings = playerData.slice({ key = "settings", default = { music = true, language = "en" } })
```

- The type of the slice is the type of its default. To give it a name, write the type at the call: `playerData.slice<<Coins>>({ key = "coins", default = { balance = 0 } })`. The default is then checked against `Coins` and may leave out its optional fields; without `<<Coins>>`, the default alone sets the type.
- The validator is inferred from the default when you give none. Fields the stored value lacks are filled from the default at load, and fields the default lacks are kept.
- Slices this build does not declare (a removed feature, another place of the universe) are kept untouched in the record.
- What is **value** is declared on the handle: `coins.total(name, measure)` for a quantity, `inventory.uniques(list)` for items that exist once. The library measures them before and after every change, so it knows when value leaves a record. A slice with nothing of value declares neither.
- `PlayerData.perItem(items, count)` measures a total summed over a list of items and counts only the items that changed.

Everything that takes a function of the data is a method of the slice handle (`total`, `uniques`, `operation`, `update`, `changed`, `beforeSave`): there `data` is typed with no annotation, and your editor completes its fields.

## 4. Read and update

```luau
local held = playerData.read(userId, settings)
if held == nil then
    return -- no session for this player: not loaded yet, or gone
end

local result = settings.update(userId, function(data)
    return { music = false, language = data.language }
end)
```

Neither yields. A change is made in memory and written by the next save; two changes with no wait between them go out in the same save. Values are immutable: every value handed out is deep-frozen, so a change in place raises instead of silently not being saved. `update` gets a private copy it may change and return, or returns a new table; returning `nil` changes nothing.

A plain `update` that lowers a declared total is refused with an error in Studio and in tests: spending is an operation. In production it is applied, counted and reported.

## 5. Operations and results

Anything that moves value is a named operation: a pure function `(data, args) -> (new data or nil, result)`. Returning `nil` refuses it, and the second value says why.

```luau
local paid = playerData.apply(userId, spend, 100)
if paid.ok then
    print("spent, balance now", paid.data.balance) -- `data`: the slice as the operation left it
elseif paid.reason == "Refused" then
    print("not enough coins, balance", paid.detail)
end
```

Every call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`, in the core and in every module. `apply` never yields. `applyAll` runs several steps on one player all or nothing, which is the shop of the example: the coins go down and the sword comes in, or nothing happens.

Under LuauSolverV2, an operation that can refuse states its results (`): (Coins?, number)`), because that solver types the results from the first `return`. An operation must be pure and must not yield: in Studio and in tests each one runs twice and must agree with itself, and a yield refuses the call with `Yielded`.

## 6. Players

`bindPlayers` loads each player who arrives, releases each player who leaves, and sends away a player whose data could not be loaded or whose session another server took. A game that wants another policy calls `playerData.loadAsync(userId)` and `playerData.releaseAsync(session)` itself; a release takes the session a load returned, never the player, so the handler of an old visit cannot release a new one.

A script that needs the data of a player who just arrived waits for it with `waitForLoad`, which yields until the record is loaded and never polls. It answers the session, or why not: `Left` (the player left first), `Timeout` (the limit you gave passed), or the reason the load was refused with. `forPlayer(player)` gives `read`, `apply`, `applyAll` with its `step` and `edit`, and `waitForLoad` already bound to that player, so a script holding a Player never passes an id.

```luau
Players.PlayerAdded:Connect(function(player)
    local mine = playerData.forPlayer(player) -- the calls below, with `player.UserId` as their id
    local loaded = mine.waitForLoad(30)
    if not loaded.ok then
        return -- "Left", "Timeout", or why the load was refused
    end
    showBalance(player, mine.read(coins))
end)
```

```luau
-- Called for every loaded profile, now and later. What it returns runs when the session ends.
playerData.observe(function(userId)
    return startPassiveIncome(userId)
end)

-- Once per change of the slice, with the old value and the name and arguments of the operation.
coins.changed(function(userId, new, old, operation, args)
    CoinsChannel.send(userId, new.balance)
end)

-- The value of a slice in every record held, then each new one: what a display binds to.
coins.observe(function(userId, value)
    CoinsChannel.send(userId, value.balance)
end)

-- Tell the client when value may not move (an outage, a handover), so it can grey out its shop.
-- The library runs on the server only: the client learns it through the game's own channel.
playerData.signals.canMoveValueChanged.connect(function(userId, canMove)
    ShopChannel.send(userId, canMove)
end)
-- At any moment: playerData.canMoveValue(userId). The server refuses the operation anyway
-- (reason "NotConfirmed"), so greying out the button only spares the player a refusal.
```

Unchanged parts of a value keep their identity: in `changed`, `old.items[id] == new.items[id]` means that item did not change, so a big inventory replicates as a patch with a comparison by reference.

The other signals (`loaded`, `saved`, `saveResolved`, `sessionLost`, `released`, `applied`) are on `playerData.signals`.

## 7. Developer products

`createReceipts` keeps one promise: **a purchase is never lost and never granted twice.** The grant and the purchase id go out in the same write, and `PurchaseGranted` is answered only once that write is saved; anything else answers `NotProcessedYet`, and Roblox asks again, on this server or another.

- `receipts.handle(productId, operation, argsOf)` binds a product to the operation that grants it.
- `receipts.handleWith(productId, grant)` takes a function of your own, for a purchase that is not one operation on the buyer. It must put the purchase in memory at once: a grant that yields is stopped where it stands, and one that raises is caught. If it had changed nothing yet, the answer is `NotProcessedYet` with nothing recorded; if it had already changed the record (a slice, or a gift sent through the inbox), its purchase id is kept with that change and it is never granted again. Check what can refuse before the first change.
- The shop is closed while value cannot move, during a shutdown, and for a buyer who has no session here.

## 8. Gifts

`createInbox` moves value from one record to another: the debit and an outgoing entry leave the sender in one write, and the credit is applied exactly once by whichever server next holds the receiver, online or not.

```luau
local gift = exampleGame.sendGift(fromUserId, toUserId, 50)
gift.settled(function(result)
    -- { ok = true } once the gift is durably in the receiver's record
end)
```

`send` never yields: the debit is in memory at once, and the `Pending` it returns settles later (`status`, `result`, `await`, `settled`). A refusal settles it at once, with the reason.

## 9. Teleports

Teleport through the library, so a player is never sent while their data is unsaved and the destination finds the record free:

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

The record is saved and released in one write, and the function runs only when that write is confirmed. When the teleport does not happen the player keeps a session here: the same one, or the record loaded again (`bindPlayers` follows it). `bindPlayers` listens to `TeleportService.TeleportInitFailed` and loads the record again for a player who was sent and never left; a game with its own policy calls `loadAsync(userId)` there. A reason of `Busy` means a transaction of the player was still undecided after a few seconds: nothing was written, try again. Nothing of value goes in `TeleportData`.

**A restart announced ahead of time.** Nothing to write: when `game.ServerRestartScheduled` fires, the library saves every record at once, and saves them all again shortly before the announced time. It keeps every session open, since a restart may come well after the time it was announced for: players who stay keep saving, and the real shutdown is handled as any other (`BindToClose`). Move your players when the event fires, as the Roblox sample does, if you want them elsewhere before it.

## 10. Studio

- **Studio never touches production data.** In Studio the stores are named for the environment `studio`, and asking for `production` there raises. A new profile starts with the `studio` value of each slice that gives one.
- **Every development check is on**, whatever the options say: values frozen, each operation run twice, each save replaying what was applied, yields refused, a plain update that lowers a total raised. A bug of the game shows in Studio, not in production.
- **Data stores need a universe.** A place file built by Rojo and opened locally has none. Publish the place once, or, in the edit flow before you press Play, give the session the ids of a published experience in the command bar: `game:SetUniverseId(1234567890)` then `game:SetPlaceId(1234567890)` (your own ids). The experience must also allow it: Game Settings, Security, *Enable Studio Access to API Services*.
- **Without API access** the library keeps the records of the server in memory. At its start in Studio the instance makes one probing read; when the error says Studio has no access to the data stores (API access off, or a place never published), it uses memory stores until the server stops and says so once, with a warning that names the cause: `memory stores in use (Studio API access is off): ...`. `playerData.storage()` answers `"memory"` then, `"roblox"` otherwise. Nothing is kept between two Studio sessions that way, and a live server never does it. The option `storage` turns it off (`"roblox"`) or asks for it (`"memory"`): see [Options](reference/options.md#storage).
- **Several players work too.** A local server test names its players with negative user ids (-1, -2, ...); the library keeps their data under keys of the `studio` environment only: see [Test players in Studio](guides/studio-and-testing.md#test-players-in-studio).

[Studio and testing](guides/studio-and-testing.md) has the rest: each forced check and what it catches, and tests in Lune with failures.

## 11. The options worth knowing

Every option has a safe default, and an unknown name raises when the instance, the slice or the operation is declared, so a typo never keeps a default silently. The full list is in [Options](reference/options.md).

| Option | Where | Default | What it does |
|---|---|---|---|
| `game`, `dataVersion` | instance | required | The prefix of the store names, and the version of the data: changing it starts from empty data, before release. |
| `mode` | instance | `"session"` | `"unlocked"` is for data with no value (settings): no owner, no lease, the last write wins per slice. |
| `writes` | instance, slice, operation | `"copy"` | What `run` and `edit` get: a private copy to change in place, or with `"clone"` the frozen value, for a big slice (thousands of items) where a copy costs milliseconds. |
| `maxBytes` | instance, slice | 262,144 | The largest encoded size of a slice. |
| `freezeValues` | instance, slice | on | The deep freeze of every value handed out. Always on in Studio and tests. |
| `strictUpdates` | instance | off | Raise on a plain update that lowers a total. Always on in Studio and tests. |
| `doubleRun`, `replayCheck`, `validateEveryWrite` | instance, slice | off | The development checks, in production. Always on in Studio and tests. |
| `detectYields` | instance | on | A yield in game code the library calls refuses the call with `Yielded`. |
| `budgetReserve` | instance | 0.5 | The share of the write budget of the experience left to your own data store requests, from 0 to under 1. |
| `debug` | instance | off | Logs every step of the protocol; `playerData.setDebug(on)` switches it live. |

**The renewal period.** A session renews its hold on the record with its periodic save, every 10 seconds in version 0.1.0. It is a constant today, not an option yet (`SessionFormat.RENEW_PERIOD_SECONDS`, with a lease of three periods). The trade-off it sets, for the day it becomes one:

| Renewal every | Requests per player per minute | Lost at worst by a crash | A dead server's record is taken after |
|---|---|---|---|
| **10 s** (today) | 6 | about 10 s | about 35 s |
| 20 s (today, only while the request budget is short) | 3 | about 20 s | about 35 s |
| 30 s | 2 | about 30 s | about 1 min 45 |
| 60 s | 1 | about 1 min | about 3 min 30 |

A player brings 20 writes a minute to the budget of the experience. The library keeps its own writes within a share of it and leaves the rest to the data stores your game uses itself (a leaderboard, a global counter): the option `budgetReserve` is your share, half by default. To read the budget of the server it needs the `Enum` global, given to `createRobloxServices` (`Enum = Enum`); without it nothing is held back. When its share is short on a busy server, or when a server budget is low or a throttle code came back, a save waits longer, up to 20 seconds after the last one and never longer: the session must stay alive. A server with few players is never slowed for its own count alone. Leaving, joining, teleporting and purchases are never held back. A normal handover (a teleport, a server change) does not wait for any of this: the holder is asked for the record and gives it, in 1.2 to 1.6 seconds as measured between live servers.

## 12. The reasons a call can return

`Reason` is one closed union for the core and every module. Match on `result.reason` and end with `PlayerData.exhaustiveMatch(result.reason)` when you want the analysis to tell you about a reason you do not handle. The ones a game meets day to day:

| Reason | Meaning | What the game does |
|---|---|---|
| `NotLoaded` | No session for this player on this server. | Wait for the load; show nothing. |
| `Refused` | The operation or the edit returned `nil`; `detail` is its result. | Tell the player (not enough coins). |
| `NotConfirmed` | Value may not move now: this server's ownership is not confirmed (a save is unconfirmed or a handover is under way). | Try again in a moment; grey out the shop with `canMoveValue`. |
| `Closed`, `Limited` | A switch, a plug-in or an `allow` hook refuses. | Tell the player the feature is closed. |
| `Busy` | A trade reserves the slice. | Try again once it is decided. |
| `Invalid`, `TooLarge` | The new value is not one the slice accepts. | A bug of the game: fix the operation. |
| `Raised`, `Yielded` | Game code raised or yielded; `detail` holds the stack. | A bug of the game: nothing was changed. |
| `Releasing`, `Closing` | The session is ending, or the server is. | Nothing; the player is leaving. |

A load can also answer `Cancelled`, `Timeout`, `Corrupt`, `NewerData`, `MigrationFailed`, `Erased`, `Unresolved`, `OtherMode` or `Held`; a teleport `SaveFailed`, `SaveUnknown`, `NotOwned`, `SendFailed` or `ReloadFailed`; a gift `SameRecord`, `NoTarget`, `OutboxFull` or `SessionEnded`. Each is described in [Reasons](reference/reasons.md).

## 13. Test your game in Lune

The library ships its simulated services, in an entry the game's own code never loads. A spec runs the same game file on a memory world: several servers over one set of stores and one clock, with failures on demand.

```luau
local Testing = require("../vendor/rbx-playerdata/src/testing")

local world = Testing.createMemoryWorld()
local exampleGame = createExampleGame(world.server("server-a"))
exampleGame.playerData.loadAsync(1234567890)
world.failNext("UpdateAsync", key, "after") -- the next write lands, then its call raises
world.advance(30) -- the clocks move; what was waiting runs
world.stop("server-a") -- a crash
```

What the memory world gives a spec:

| Member | What it does |
|---|---|
| `server(jobId)` | the services of one more server, to give to `createPlayerData` |
| `advance(seconds)` | moves the clock and runs what became due: retries, periodic saves, leases |
| `failNext(op, key, when)` | the next `"UpdateAsync"`, `"GetAsync"` or `"SetAsync"` on `key` fails once, `"before"` with nothing written or `"after"` the write landed |
| `setOutage(down)` | every call of every server fails while it is set |
| `stop(jobId)`, `freeze(jobId)`, `thaw(jobId)`, `close(jobId)` | a crash, a server that hangs then wakes, a shutdown |
| `stored(store, key)`, `put(store, key, value)` | what a key holds, and a write from outside, as a tool would make |
| `warnings`, `failures`, `counts`, `logs` | what the servers reported |

`Testing.checkDeclarations(declare)` runs the declarations of the whole game on a test instance and raises on a collision (two slices with one key, two operations with one name, a slice named like the zone of a module), naming both declarations with their file and line.

## 14. Game code must not yield

Every function of yours the library calls runs to its end in one go: `run`, an edit, `validate`, a codec, a migration, `totals`, `uniques`, a `beforeSave` collector, a listener of `changed` or of `playerData.signals`, a binder of `observe`, the hooks of a plug-in, the grant of a receipt. Each runs in a coroutine of its own; one that yields (`task.wait`, a data store call, an event's `Wait`) is stopped where it yields, its thread is closed, and the rest of it never runs (requirement A12). What that means for each kind:

| Kind | When it yields |
|---|---|
| `run`, edit, validator, codec, total, unique list | the operation or the update is refused with `Yielded`, and nothing changes |
| codec, migration or validator at a load | the load is refused with `Yielded` |
| `beforeSave` collector | its slice keeps its value, the save goes on, and it is reported |
| listener, binder, plug-in hook | the change already happened: it is reported, and the other listeners run |
| grant of a receipt | the purchase is not acknowledged; if the grant changed the data before it yielded, its purchase id is kept with what it changed, so it is never granted twice |

Your own handlers that must not yield can use the same check: `PlayerData.noYield(fn, ...)` returns what `fn` returned, and raises "Yielding is not allowed" with the stack of the place it yielded. A Lune spec of the game calls each of these functions once, on the defaults or on samples you give, and fails on a yield or an error:

```luau
Testing.checkGameCode(function(playerData)
    Inventory.declare(playerData)
    Shop.declare(playerData)
end)
```


## Before you release

Set up Roblox's native alerts first ([documentation](https://create.roblox.com/docs/production/analytics/alerts)): in the Creator Hub, **Configure > Alerts**, with a webhook, on the data store metrics (requests, errors, storage). They need no code and see what the game's own reports cannot: a server that crashed, a store whose requests fail everywhere at once. The counters the library reports (the option `count` of `createRobloxServices`) come next.

## Next

- [Recipes](guides/recipes.md): what games do every day, and [Troubleshooting](guides/troubleshooting.md).
- [Named operations](concepts/operations.md) and [When value can move](concepts/moving-value.md).
- [Sessions and the lease](concepts/sessions.md): what happens when a player changes server.
- [Modules](concepts/modules.md): receipts, gifts, trades, audit, switches, player text.
- [API reference](reference/api.md) and [Guarantees](guarantees.md).
