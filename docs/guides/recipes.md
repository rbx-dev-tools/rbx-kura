# Recipes

What a game does every day, each in a few lines you can copy: rewards, a shop, gifts, a leaderboard, a display, and the tools support needs. Every block on this page is analysed under both Luau type solvers and run by the specs of the library.

A recipe is a function that takes what it needs, or a few lines of your server script. In both, `store` is your store, `Kura` the module, and `coins`, `earn` and `spend` the slice and the operations of [the setup](#the-setup) below. Call each once, with your other declarations, **before any player is loaded**.

## The setup

The recipes start from a slice of coins that are value, with an operation that earns and one that spends:

<!-- example: recipes/coins -->
```luau
type Coins = { balance: number }

local function declareCoins(store: Kura.Store)
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        -- Coins are value: lowering them is a move of value, which an operation does.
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
    -- An operation that can refuse states its results: nil refuses, the second value says why.
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, amount: number): (Coins?, number)
            if amount <= 0 or data.balance < amount then
                return nil, data.balance
            end
            data.balance -= amount
            return data, data.balance
        end,
    })
    return { coins = coins, earn = earn, spend = spend }
end
```

## Rewards and progress

### Daily reward

A reward claimed once a day has a [page of its own](daily-reward.md).

### Offline earnings

<!-- example: recipes/offlineEarnings -->
```luau
local PER_SECOND, MAX_AWAY_SECONDS = 1, 8 * 3600

-- Call it before any player is loaded.
return function(store: Kura.Store, earn: Kura.Operation<number, nil>)
    -- At each load, the time away the data store service measured is paid, once per session.
    return store.observe(function(id)
        -- World records are observed too, and their id is a string.
        if type(id) ~= "number" then
            return nil
        end
        local info = store.info(id)
        local away = if info ~= nil then info.awaySeconds else nil
        -- Nil on a first visit, or when the record cannot say: nothing is guessed.
        if away ~= nil then
            store.apply(id, earn, math.floor(math.min(away, MAX_AWAY_SECONDS) * PER_SECOND))
        end
        return nil
    end)
end
```

`awaySeconds` comes from two stamps of the data store service, the write that took the record for this session and the last save of the session before, so two servers whose clocks differ by an hour pay the same. It is over the true time away by one renewal period at most (a crash), never under, and `nil` on a first visit or when the record cannot say. Each session is told its own time away, so every second is paid once; a crash before the first save loses the payment with the session, and the next load does not pay it again. See [Time away and offline earnings](../concepts/sessions.md#time-away-and-offline-earnings).

### A first visit

<!-- example: recipes/firstVisit -->
```luau
-- Call it before any player is loaded. `welcome` is the game's: a tutorial, a starter screen.
return function(store: Kura.Store, welcome: (userId: number, visits: number) -> ())
    return store.signals.loaded.connect(function(id, isNew, sessions)
        -- `isNew` is true for the load that created the record, and for no other load.
        if isNew and type(id) == "number" then
            welcome(id, sessions)
        end
    end)
end
```

`isNew` is true for the first player session of a record only: a record played before this version of the library counts its sessions from the number of times it was taken, so an existing player is never welcomed again. `store.info(id)` gives the same facts later, with `created` and `updated`, the times of the data store service; a grant that must happen once is still an operation that checks a field of its slice ([Once per player](../concepts/operations.md#once-per-player)), since a welcome can fail half way.

### Cooldowns

An action a player may repeat only after a wait: a chest once an hour, an emote every ten seconds. The slice holds, per action, the time it is allowed again; an `allow` hook refuses the action with `"Limited"` before it runs, and the action and the start of its wait are one `applyAll`:

<!-- example: recipes/cooldowns -->
```luau
type Cooldowns = { nextAt: { [string]: number } }
type Start = { name: string, at: number }

-- The wait after each guarded operation, in seconds, by its name.
local SECONDS: { [string]: number } = { ["Emotes.wave"] = 10, ["Chests.open"] = 3600 }

-- Call it before any player is loaded. `now` answers seconds on one clock every server shares.
return function(store: Kura.Store, now: () -> number)
    local cooldowns = store.slice<<Cooldowns>>({ key = "cooldowns", default = { nextAt = {} } })
    -- Pure: the time is an argument, never read by the operation.
    local start = cooldowns.operation({
        name = "Cooldowns.start",
        run = function(data, began: Start)
            data.nextAt[began.name] = began.at + (SECONDS[began.name] or 0)
            return data, nil
        end,
    })
    local clear = cooldowns.operation({
        name = "Cooldowns.clear",
        run = function(data, name: string)
            data.nextAt[name] = nil
            return data, nil
        end,
    })

    -- Seconds left before `name` is allowed again, 0 when it is. Never more than the full wait:
    -- a time set by a server whose clock was ahead cannot make a wait longer.
    local function peek(userId: Kura.Id, name: string): number
        local held = store.read(userId, cooldowns)
        local nextAt = held and held.nextAt[name]
        return if nextAt ~= nil then math.clamp(nextAt - now(), 0, SECONDS[name] or 0) else 0
    end

    -- A guarded operation still waiting is refused with "Limited" before it runs.
    store.allow(function(request)
        local name = request.operation
        if name ~= nil and SECONDS[name] ~= nil and peek(request.id, name) > 0 then
            return "Limited"
        end
        return nil
    end)

    -- Applies a guarded operation and starts its wait, all or nothing.
    local function use<A, R>(userId: number, operation: Kura.Operation<A, R>, args: A): Kura.StepsResult
        return store.applyAll({
            store.step(userId, operation, args),
            store.step(userId, start, { name = operation.name, at = now() }),
        })
    end

    return { peek = peek, use = use, clear = clear }
end
```

`waits.use(userId, openChest, 50)` answers `{ ok = false, reason = "Limited" }` while the chest waits, and changes nothing. `waits.peek(userId, "Chests.open")` gives the seconds left, for a timer on screen. `store.apply(userId, waits.clear, "Chests.open")` ends a wait: an admin command, a product that skips it.

**The clock.** The wait is kept in the record, so a player who leaves and joins another server finds it there, and that server compares the stored time with its own `now`. `os.time` differs from one server to another (requirements, section 0), and only the data store service's stamps are one clock for every server. Pass `now` a clock every server shares; with `os.time`, `peek` clamps the wait to its full length, so a server whose clock is behind never makes a wait longer, and one whose clock is ahead shortens it by that offset at most.

### Perks granted and taken back

A perk is a flag a player owns: a faster walk, a title, a lobby room. Granting it and taking it back are both operations, so `signals.applied` and `changed` see each one:

<!-- example: recipes/perks -->
```luau
type Perks = { owned: { [string]: boolean } }

-- Call it before any player is loaded.
return function(store: Kura.Store)
    local perks = store.slice<<Perks>>({ key = "perks", default = { owned = {} } })
    -- `data` is a private copy an operation may change in place and return.
    local grant = perks.operation({
        name = "Perks.grant",
        run = function(data, perk: string): (Perks?, string?)
            if data.owned[perk] then
                return nil, "AlreadyOwned"
            end
            data.owned[perk] = true
            return data, nil
        end,
    })
    -- Taken back by an admin, a refund or the end of an event: an operation too, so `applied`
    -- and `changed` see it.
    local revoke = perks.operation({
        name = "Perks.revoke",
        run = function(data, perk: string): (Perks?, string?)
            if not data.owned[perk] then
                return nil, "NotOwned"
            end
            data.owned[perk] = nil
            return data, nil
        end,
    })
    local function has(userId: number, perk: string): boolean
        local held = store.read(userId, perks)
        return held ~= nil and held.owned[perk] == true
    end
    return { grant = grant, revoke = revoke, has = has }
end
```

`store.apply(userId, perks.grant, "vip")` refuses a perk the player owns with the detail `"AlreadyOwned"`, and `revoke` one they do not own with `"NotOwned"`; nothing changes then. A perk sold as a developer product is a grant of the [receipts module](../modules/receipts.md), which must never refuse for good: give a player who owns the perk already something else instead.

## Buying and giving

### A purchase in a shop

<!-- example: recipes/shopPurchase -->
```luau
local PRICES: { [string]: number } = { sword = 100, shield = 80 }

return function(store: Kura.Store, spend: Kura.Operation<number, number>)
    local bag = store.slice({ key = "bag", default = { items = {} :: { [string]: string } } })
    local add = bag.operation({
        name = "Bag.add",
        run = function(data, item: { id: string, kind: string }): ({ items: { [string]: string } }?, string?)
            if data.items[item.id] ~= nil then
                return nil, "AlreadyOwned"
            end
            data.items[item.id] = item.kind -- `data` is a private copy
            return data, nil
        end,
    })
    return function(userId: number, itemId: string, kind: string): string
        local price = PRICES[kind]
        if price == nil then
            return "No such item."
        end
        local bought = store.applyAll({
            store.step(userId, spend, price),
            store.step(userId, add, { id = itemId, kind = kind }),
        })
        local refused = if not bought.ok and bought.reason == "Refused" then "You cannot buy this." else "Try again."
        return if bought.ok then "Bought." else refused
    end
end
```

`applyAll` runs both steps on one player, all or nothing. If the items exist once (a numbered pet, a unique skin), give their ids in the [`valuables`](../modules/transfers.md) of the slice so the library can follow each id.

### A developer product

<!-- example: recipes/developerProduct -->
```luau
local COINS_500 = 1234567890 -- the id of your developer product

local receipts = Receipts.create(store) -- before any player is loaded
local purchase = coins.operation({
    name = "Coins.purchase",
    run = function(data, amount: number)
        data.balance += amount
        return data, data.balance
    end,
})
-- The coins and the purchase id are saved in the same write.
receipts.handle(COINS_500, purchase, function(_receipt)
    return 500
end)

game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
    -- "PurchaseGranted" once that write is saved, else "NotProcessedYet": Roblox asks again.
    return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
        then Enum.ProductPurchaseDecision.PurchaseGranted
        else Enum.ProductPurchaseDecision.NotProcessedYet
end
```

More in [Receipts](../modules/receipts.md).

### A gift to a friend

Check the recipient first, as the [gifts page](../modules/transfers.md#the-smallest-gift) says: a gift to an account that never plays waits for good.

<!-- example: recipes/giftToFriend -->
```luau
-- Call it before any player is loaded.
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>)
    local inbox = Inbox.create(store)
    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, nil)
            local left = data.balance - gift.amount
            return if gift.amount > 0 and left >= 0 then { balance = left } else nil, nil
        end,
    })
    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            data.balance += gift.amount
            return data, nil
        end,
    })
    local coinGift = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })

    return function(fromId: number, toId: number, amount: number, tell: (message: string) -> ())
        local sent = inbox.send(fromId, toId, coinGift, { amount = amount }) -- never yields
        sent.settled(function(result)
            -- "unresolved": the coins have left and will arrive later. Never give them back.
            local unsent = if sent.status() == "unresolved" then "On its way." else "Not sent."
            tell(if result.ok then "Delivered." else unsent)
        end)
    end
end
```

More in [Transfers](../modules/transfers.md): the friend may be offline or on another server.

### An admin gives coins

<!-- example: recipes/adminGive -->
```luau
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>)
    local giveCoins = coins.operation({
        name = "Admin.giveCoins", -- named, so the order names it and `applied` shows it
        run = function(data, amount: number)
            data.balance += amount
            return data, data.balance
        end,
    })
    local orders = Orders.create(store) -- before the first load
    -- Yields. Check who asks before calling it. The ticket id makes a retry safe.
    return function(userId: number, amount: number, ticket: string): string
        local placed = orders.applyAsync(userId, ticket, giveCoins, amount, { by = "support" })
        if not placed.ok then
            -- "Duplicate": this ticket is in the record already, from an earlier try.
            if placed.reason ~= "Duplicate" then
                return `Not given: {placed.reason}. Try again with the same ticket.`
            end
        end
        return "Given: at the player's next load, or their server's next save."
    end
end
```

The call takes no session and no lock: one conditional write adds the order to the player's record, wherever the player is, and whoever holds the record applies it once, by the operation it names, in the same write that removes it. A player who never played gets a record that waits for them. A hold, a lift and refunds go through the same call: see [Orders](../modules/orders.md). A support bot or a web service with no Roblox server places the same order with `lune run order` over Open Cloud: see [Placing an order from outside the game](../modules/orders.md#placing-an-order-from-outside-the-game).

## Showing data

### A leaderboard

<!-- example: recipes/leaderboard -->
```luau
local board = game:GetService("DataStoreService"):GetOrderedDataStore("coinsBoard")
-- The latest balance of each player since the last flush: one write per player per minute.
local waiting: { [number]: number } = {}

-- Fires after every operation that changed something. A plain `update` does not fire it.
store.signals.applied.connect(function(event)
    local userId, balance = event.id, event.balances.coins -- the total named "coins"
    if type(userId) == "number" and balance ~= nil then
        waiting[userId] = balance
    end
end)

task.spawn(function()
    while true do
        task.wait(60)
        local batch = waiting
        waiting = {}
        for userId, balance in batch do
            pcall(board.SetAsync, board, tostring(userId), balance)
        end
    end
end)
```

`applied` tells you each operation that changed something, with the amounts after it, so no record is read to feed the board. It does not fire at a load nor for a plain `update`. An ordered data store is yours: name it per environment if Studio must not write the production board.

### A display on the client

The server sends the value at the load, at each change, and when the client asks:

<!-- example: recipes/clientDisplay -->
```luau
local Players = game:GetService("Players")
local remote = game:GetService("ReplicatedStorage").CoinsChanged -- a RemoteEvent

local function show(id: Kura.Id, balance: number)
    local player = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
    if player ~= nil then
        remote:FireClient(player, balance)
    end
end

-- Every change after the load.
coins.changed(function(id, new)
    show(id, new.balance)
end)
-- The value at the load, which fires no `changed`.
store.observe(function(id)
    local held = store.read(id, coins)
    if held ~= nil then
        show(id, held.balance)
    end
    return nil
end)
-- A client whose scripts started after the load asks for the value once.
remote.OnServerEvent:Connect(function(player)
    local held = store.read(player.UserId, coins)
    if held ~= nil then
        show(player.UserId, held.balance)
    end
end)
```

and a LocalScript under the label shows it:

<!-- example: recipes/clientScript -->
```luau
local remote = game:GetService("ReplicatedStorage"):WaitForChild("CoinsChanged")
local label = script.Parent -- a TextLabel

remote.OnClientEvent:Connect(function(balance: number)
    label.Text = tostring(balance)
end)
remote:FireServer() -- ask for the current value
```

The client is only told; it never writes data.

## Other kinds of data

### A strict shape for a slice

A slice keeps the fields its stored value has, even those its type does not name: a field an old build left, or a newer build added, stays in the value and is saved again. A game that wants one slice closed gives it a strict `validate`. Types are erased at run time, so the validator is the one place that says which fields exist, an optional field (`lastDaily: number?`) and a nested record (`pet`) included. A stored value that fails it refuses the load as `Corrupt`, or as `MigrationFailed` when a step of this load produced it, and is never reset to the default.

<!-- example: recipes/strictShape -->
```luau
type Pet = { name: string, nickname: string? }
type Profile = { balance: number, lastDaily: number?, pet: Pet }

-- Luau refines `type(value) == "table"` to `table`, a type it will neither index nor iterate:
-- the cast says what the check just proved.
local function asTable(value: unknown): { [unknown]: unknown }?
    if type(value) == "table" then
        return value :: { [unknown]: unknown }
    end
    return nil
end

-- A pet: a `name`, an optional `nickname`, and no other field.
local function isPet(value: unknown): boolean
    local pet = asTable(value)
    if pet == nil then
        return false
    end
    for key in pet do
        if key ~= "name" and key ~= "nickname" then
            return false
        end
    end
    return type(pet.name) == "string" and (pet.nickname == nil or type(pet.nickname) == "string")
end

-- A profile: a `balance`, an optional `lastDaily`, a `pet`, and no other field. A load whose
-- stored value fails it is refused as `Corrupt` or `MigrationFailed`, and never reset.
local function isProfile(value: unknown): boolean
    local profile = asTable(value)
    if profile == nil then
        return false
    end
    for key in profile do
        if key ~= "balance" and key ~= "lastDaily" and key ~= "pet" then
            return false
        end
    end
    return type(profile.balance) == "number"
        and (profile.lastDaily == nil or type(profile.lastDaily) == "number")
        and isPet(profile.pet)
end

return function(store: Kura.Store)
    return store.slice<<Profile>>({
        key = "profile",
        default = { balance = 0, pet = { name = "" } },
        validate = isProfile,
    })
end
```

A game may use `t.strictInterface` from the `t` library instead of writing the validator by hand; nothing here runs it, since the repository holds no third-party library. To refuse a slice no build declares, rather than a field, set `unknownSlices = "refuse"` ([options](../reference/options.md#unknownslices)).

### Records that are not players

A world, held by the server that runs it even with no player on it, is a record like a player's, in a second store with a name of its own. Its id is a string such as `"w-1234"`: letters, digits, `_` and `-`, never only digits (that reads as a user id that was not converted). The server loads it with `loadAsync`, changes it with operations, and the periodic saves carry it. Kura releases it at `BindToClose` with every other record, within the close budget; `releaseAsync(session)` releases it earlier, when the world closes before the server. The next server takes it as it takes a player: at once after a release, and after a crash once the crashed holder's hold has run out (about 35 seconds at the default [`renewSeconds`](../reference/options.md#renewseconds)).

<!-- example: recipes/worldRecord.hold -->
```luau
type Terrain = { hold: string, regions: { [string]: string } }

-- A second store, with a name of its own: its records are worlds, not players.
local worlds = Kura.createStore({ storeName = "worlds" })
local terrain = worlds.slice<<Terrain>>({ key = "terrain", default = { hold = "", regions = {} } })

local takeHold = terrain.operation({
    name = "Terrain.takeHold",
    run = function(data, token: string)
        return { hold = token, regions = data.regions }, nil
    end,
})

-- The server that runs the world loads it, with no player on it. Yields. Kura releases it when
-- the server shuts down; `worlds.releaseAsync(loaded.value)` releases it before.
local function openWorld(worldId: string): boolean
    local loaded = worlds.loadAsync(worldId) -- a string id: "w-1234"
    if not loaded.ok then
        return false
    end
    -- A token of this hold, made here and written by an operation.
    local token = string.sub(game:GetService("HttpService"):GenerateGUID(false), 1, 8)
    worlds.apply(worldId, takeHold, token)
    return true
end
```

The record lives in the data store `worlds.world`, under the key `ww-1234` (`worlds.nameOf("w-1234")` says so). The two stores of a server share one write budget.

**Big bytes stay outside Kura.** The terrain of a world (regions of up to 4 MB a key) goes in plain DataStore keys, and a slice of the world record keeps what points at them, with the token of the hold that wrote them. The bytes are written **before** the record points at them, under a key named for the hold: a crash between the two writes leaves a key nothing points at, never a pointer to missing bytes, and a server that lost the world without knowing it writes under its own token, which the record never names, so it cannot overwrite the bytes the record points at. A key no record points at any more can be removed by a cleanup of the game.

<!-- example: recipes/worldRecord.bytes -->
```luau
local regionStore = game:GetService("DataStoreService"):GetDataStore("worldRegions")

local pointTo = terrain.operation({
    name = "Terrain.pointTo",
    run = function(data, args: { region: string, key: string })
        local regions = table.clone(data.regions)
        regions[args.region] = args.key
        return { hold = data.hold, regions = regions }, nil
    end,
})

-- The bytes first, under a key named for this hold; then the record points at them. Yields.
local function saveRegion(worldId: string, region: string, bytes: buffer): boolean
    local data = worlds.read(worldId, terrain)
    if data == nil then
        return false -- not held here
    end
    local key = `{worldId}/{region}/{data.hold}`
    if not pcall(regionStore.SetAsync, regionStore, key, bytes) then
        return false
    end
    return worlds.apply(worldId, pointTo, { region = region, key = key }).ok
end

-- One slice of a world this server does not hold: one read, never a write. Yields.
local function regionsOf(worldId: string): { [string]: string }?
    local view = worlds.viewAsync(worldId)
    if not view.ok or not view.value.exists then
        return nil
    end
    local data = view.value.read(terrain)
    return if data ~= nil then data.regions else nil
end
```

To read one slice of a world no server holds here, `viewAsync` then the slice: the same one request whatever slice is read, never a write.

**Anything of value lives in the record, never only in the region bytes.** The contents of a chest, an item left on the ground, a block a player can mine and sell: each is in a slice of the world record that declares it among its valuables, and the region bytes keep only what has no value (the shape of the terrain, the look of the chest). The bytes are written outside Kura with no lock and no epoch: a crash between them and the record, or a server that lost the world without knowing it, can leave them a step ahead of or behind the record. That is harmless for the shape of the terrain and a copy or a loss for an item. In the record, a move of value is all or nothing with the player's record (a transaction or the inbox, below), a crash loses only what came after the last save, and the next server finds exactly what that save holds.

<!-- example: recipes/worldRecord.chest -->
```luau
type Chest = { items: { [string]: boolean } }

-- What a world holds of value (a chest's contents, an item left on the ground) is a slice of its
-- record that declares it, never only a part of the region bytes.
local chest = worlds.slice<<Chest>>({
    key = "chest",
    default = { items = {} },
    valuables = {
        items = function(data: Chest): { [string]: boolean }
            return data.items
        end,
    },
})

local putInChest = chest.operation({
    name = "Chest.put",
    run = function(data, item: string)
        local items = table.clone(data.items)
        items[item] = true
        return { items = items }, nil
    end,
})
```

**Moving value between a player and a world** (a chest, an item left on the ground, the creation of a world in its owner's list) is in [Players and worlds](../transactions.md#players-and-worlds). In short: a transaction works only when one instance holds both records, and the inbox crosses two instances only when they name the world's key the same, so a game that wants to move value between its two stores gives both the same `storeName` (the worlds then live in `<storeName>.world`) rather than the separate `"worlds"` above.

### How many records a server can hold

Every record a server holds costs one write each renewal period (10 s, stretched to 20 s at most when the budget is short), and its release at shutdown one more. A server writes 60 + 40 x its players a minute, and BindToClose leaves 25 s. A game that holds a record per region with few players on the server runs out of both. **The rule: a server holds at most (60 + 40 x players) / 6 records, its players counted.** That is 10 with no player, 16 with one, 43 with five, 76 with ten, 143 with twenty. Under it, the bench measured no move refused and every record released at shutdown; past it, the renewals fall behind (moves of value are refused with `NotConfirmed`, the player keeps playing) and the shutdown leaves records locked.

Measured with `lune run transactions -- capacity` (a server holds the region records and its players, the players and the regions move coins and items, then the server shuts down; 3 seeds a pair, no injected fault, 2026-12-03):

| Players | Regions held | Released at shutdown | Moves refused (`NotConfirmed`) | Next server's longest wait |
|---|---|---|---|---|
| 0 | 10 | 30 of 30 | 2 of 347 | 1 s |
| 0 | 20 | 1 of 60 | 200 of 377 | 38 s |
| 1 | 10 | 33 of 33 | 0 of 388 | 1 s |
| 1 | 20 | 56 of 63 | 20 of 416 | 38 s |
| 5 | 50 | 165 of 165 | 1 of 419 | 2 s |
| 5 | 75 | 173 of 240 | 193 of 442 | 38 s |
| 10 | 75 | 255 of 255 | 0 of 424 | 1 s |
| 10 | 100 | 327 of 330 | 46 of 443 | 38 s |
| 20 | 100 | 360 of 360 | 0 of 422 | 1 s |
| 20 | 150 | 510 of 510 | 12 of 424 | 22 s |

Past the rule nothing of value is copied or lost (every run of the bench checks it): a record the shutdown did not release keeps its last save whole, a transaction it held is finished by its next load, and the next server waits out the lease, about 35 s, to take it. What is lost is the change since that save. Kura releases first the records that would lose a move of value, so a short shutdown loses progress before it loses a trade.

**At a renewal period of 60 s** (a store of regions with `renewSeconds = 60`, [options](../reference/options.md#renewseconds)) the renewals cost one write a record a minute, six times less, but the shutdown still has its 25 s, and **the rule stays the same**: (60 + 40 x players) / 6 records. Past it, the cost is higher than at 10 s: a record the shutdown did not release waits out a lease of 180 s, so the next server takes it after about 190 s instead of 35 s. Measured the same way (`lune run transactions -- capacity --renew 60`, 3 seeds a pair, 2026-12-03):

| Players | Every record released at shutdown up to | First pair past it |
|---|---|---|
| 0 | 10 regions | 20: 33 of 60 released, next wait 189 s |
| 1 | 10 regions | 20: 61 of 63 |
| 5 | 50 regions | 75: 227 of 240 |
| 10 | 200 regions | 300: 645 of 930 |
| 20 | 400 regions (the largest measured) | |

With five players or more a server at 60 s released far more than the rule, because its budget is full when the shutdown begins; but how much a Roblox server's budget holds beyond its rate is not measured (the fake takes three minutes of it, a guess), so the rule does not count on it. Moves of value are refused (`NotConfirmed`) only well past it: none up to 30 regions with no player, 50 with one.

Three more limits are the experience's, not the server's: every server shares 300 + 20 x players writes a minute, so the regions held by servers with no player, across the whole experience, stay under about 50 at once; a new server can load about 120 records in its first two minutes, so a world of hundreds of regions is loaded as players reach them, not at start; and the next server loads the regions of a server that shut down at its own budget, the same rule.

## Moving players

### Teleport a player

Teleport through the library, so a player is never sent while their data is unsaved, and the destination finds the record free:

<!-- example: recipes/teleport -->
```luau
local result = store.teleportAsync(player.UserId, function()
    TeleportService:TeleportAsync(placeId, { player })
end, function()
    return player.Parent == nil -- the player left meanwhile
end)
if not result.ok then
    -- "SaveFailed", "SaveUnknown", "SendFailed"...: the player stays, with a session here
    print("teleport refused:", result.reason)
end
```

The record is saved and released in one write, and your function runs only once that write is confirmed. When the teleport does not happen the player keeps a session here: the same one, or the record loaded again (`bindPlayers` follows it, and loads the record again on `TeleportService.TeleportInitFailed`). `Busy` means a transaction of the player (a trade) was still undecided after a few seconds: nothing was written, try again. Nothing of value goes in `TeleportData`.

**A restart announced ahead of time** needs no code. When `game.ServerRestartScheduled` fires, the library saves every record at once, and again shortly before the announced time. Sessions stay open, since a restart may come late: the real shutdown is handled as any other (`BindToClose`). Move your players when the event fires if you want them elsewhere before it.

Resetting, erasing, repairing, exporting and restoring a record are for a tool, not the game: [Support tools](support-tools.md).
