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

### Reward another player, online or not

A new player joins through an invitation, and the player who invited them earns 50 coins. The referrer may be on this server, on another one, or offline: the reward is an order, placed in their record, applied once by whoever holds it.

<!-- example: recipes/rewardReferrer -->
```luau
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>)
    local creditReferral = coins.operation({
        name = "Referral.credit",
        run = function(data)
            data.balance += 50 -- a reward creates coins: no other record paid them
            return data, nil
        end,
    })
    local orders = Orders.create(store) -- before the first load
    -- Yields. Call it when `newUserId` joins for the first time, with the id of whoever invited them.
    return function(referrerId: number, newUserId: number): string
        -- One order per new player: its id makes a retry or a second join safe, and its sender
        -- is its own, so a popular referrer never fills the 10 orders one sender may leave.
        local placed =
            orders.applyAsync(referrerId, "invite-" .. newUserId, creditReferral, nil, { by = "invite-" .. newUserId })
        if not placed.ok and placed.reason ~= "Duplicate" then
            return `Not credited: {placed.reason}. Try again with the same call.`
        end
        return "Credited: at the referrer's next load, or their server's next save."
    end
end
```

The order id `"invite-" .. newUserId` makes a retry or a second join of the same player safe: the call answers `Duplicate`, which means the order is already there, and the reward is given once. The sender (`by`) is also one per new player, because the record accepts only 10 pending orders of the same sender (`maxPerSender`): with one fixed sender, a referrer who is offline while 11 friends join would refuse the eleventh. The 100 pending orders of a record (`maxPending`) still bound the wait, and an owner applies them at its next save or load. The reasons and limits are on [the Orders page](../modules/orders.md#what-the-calls-answer).

Why not the [inbox](../modules/transfers.md) or the gifts: a gift moves value that a debit took from the sender, and nobody pays this reward, so it creates value and has no debit to pair with.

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
type Settings = { name: string, regions: { string } }

-- A second store, with a name of its own: its records are worlds, not players.
local worlds = Kura.createStore({ storeName = "worlds" })
local settings = worlds.slice<<Settings>>({ key = "settings", default = { name = "", regions = {} } })

-- The server that runs the world loads it, with no player on it. Yields. Kura releases it when
-- the server shuts down; `worlds.releaseAsync(loaded.value)` releases it before.
local function openWorld(worldId: string): boolean
    return worlds.loadAsync(worldId).ok -- a string id: "w-1234"
end

-- One slice of a world this server does not hold: one read, never a write. Yields.
local function regionsOf(worldId: string): { string }?
    local view = worlds.viewAsync(worldId)
    if not view.ok or not view.value.exists then
        return nil
    end
    local data = view.value.read(settings)
    return if data ~= nil then data.regions else nil
end
```

The record lives in the data store `worlds.world`, under the key `ww-1234` (`worlds.nameOf("w-1234")` says so). The stores of a server share one write budget. To read one slice of a world no server holds here, `viewAsync` then the slice: the same one request whatever slice is read, never a write.

**What a world holds of value lives in its record.** The contents of a chest, an item left on the ground: each is a slice of the world record that declares it among its valuables. A move of value is then all or nothing with the player's record, a crash loses only what came after the last save, and the next server finds exactly what that save holds.

<!-- example: recipes/worldRecord.chest -->
```luau
type Chest = { items: { [string]: boolean } }

-- What a world holds of value (a chest's contents, an item left on the ground) is a slice of its
-- record that declares it.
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

**Moving value between a player and a world** (a chest, an item left on the ground, the creation of a world in its owner's list) is one trade over the stores of the server, `Transactions.create(players, { instances = { worlds } })`: [Players and worlds](../transactions.md#players-and-worlds).

### Terrain as records

The terrain of a world is records too, one per region, in a third store. A player loads at most four regions, players gather in the same ones, and a region weighs about 100 KB, rarely up to 3 MB: a server holds a few dozen regions at most, which Kura holds like any record, with its lock, its epoch and its trades. Nothing of the terrain goes in a plain DataStore key beside Kura.

- `players`: the players, renewed every 10 s.
- `worlds`: one record per world, its settings, its chests, the items on its ground, the list of its regions, every 10 s.
- `regions`: one record per region, `"w123-r12"`, its blocks as bytes, every 30 s. The server loads a region when a player comes near and releases it when nobody is near.

One transactions module over the three moves value between any of them in one trade.

<!-- example: recipes/terrainRegions.stores -->
```luau
-- 4 bytes a cell: the id of its block, 0 for air. A block mined becomes the item of that id.
type Region = { blocks: string }
type Bag = { items: { [string]: boolean } }

local CELLS = 4096

local players = Kura.createStore({ storeName = "players" })
local worlds = Kura.createStore({ storeName = "worlds" }) -- settings, chests, the list of regions
local regions = Kura.createStore({ storeName = "regions", renewSeconds = 30 })
-- One module over the three stores, created before any record is loaded.
local transactions = Transactions.create(players, { instances = { worlds, regions } })

local region = regions.slice<<Region>>({
    key = "region",
    default = { blocks = string.rep("\0", CELLS * 4) },
    -- Stored as a buffer: base64, or zstd then base64 when that is shorter.
    serializer = Kura.serializers.record({ blocks = "" }, { blocks = Kura.serializers.bytes }),
    -- Every write rewrites the whole record, about 6 a minute for a region mined with a commit
    -- every 30 s: 600 KB keeps it under the 4 MB a key may take a minute. A change past it is
    -- refused with "TooLarge", and the commit that carries it changes nothing.
    maxBytes = 600000,
})
local bag = players.slice<<Bag>>({
    key = "bag",
    default = { items = {} },
    valuables = {
        items = function(data: Bag): { [string]: boolean }
            return data.items
        end,
    },
})

-- The server loads a region when a player comes near it ("w123-r12"), with no player of its
-- own, and releases it when nobody is near. Yields.
local function openRegion(regionId: string): boolean
    return regions.loadAsync(regionId).ok
end
```

**The limits of a region record**, with the region's bytes stored as a buffer (`serializers.bytes`: base64, or zstd level 1 then base64 when that is shorter, section 0 of the [requirements](../requirements.md#0-platform-constraints)). Every size below is the length of the JSON, which is what each limit counts:

| Region's bytes | Layered terrain | Terrain, 10 % of cells random | 30 % random | Bytes that do not compress |
|---|---|---|---|---|
| 100 KB | 5 KB | 25 KB | 48 KB | 133 KB |
| 3 MB | 99 KB | 669 KB | 1.38 MB | 4.00 MB: refused |

Measured with the bench's emulation of `JSONEncode`, which gives the lengths the real service measured (`values.md`); real terrain falls between the columns, so measure yours with `HttpService:JSONEncode`.

- **The size of a slice**: 262,144 bytes of JSON by default, so a region must set its own [`maxBytes`](../reference/options.md#maxbytes). Bytes that do not compress pass the default from about 196 KB.
- **The size of a record**: the declared slices take 3 MiB of JSON together at most, and an edit past it is refused with `TooLarge`; the service refuses a value of 4,194,304 bytes. Bytes that do not compress fit up to about 2.36 MB in Kura (3.15 MB for the service alone): a 3 MB region of such bytes does not fit, and must be split into smaller records (spec `regionLimits`, which checks these limits).
- **The writes of a key**: the documented limit is 4 MB written a minute per key, never seen on the real service yet (section 0), and every write rewrites the whole record. A region nobody mines is written twice a minute (renewal every 30 s); one mined with a commit every 30 s about 6 times (`lune run mining -- cost`), so it should stay under about 650 KB of JSON; a 3 MB region of incompressible bytes renewed every 30 s would write 8 MB a minute. **Set `maxBytes` on the region slice** to 4 MB divided by the writes a minute: a commit that would grow the region past it is refused (`TooLarge` on the region's step) and changes nothing, the blocks back in the terrain and no item made. Past that, split regions or compress better.
- **How many records**: each costs 60 / `renewSeconds` writes a minute, 6 at 10 s and 2 at 30 s, so the rule of [How many records a server can hold](#how-many-records-a-server-can-hold) counts a region at 30 s as a third of a record: a server stays under it while 6 x (players + worlds) + 2 x regions stays under 60 + 40 x players. Four regions for each player apart is 14 writes a player a minute against the 40 a player brings, so the server's rate never binds with players on it. What binds is the experience's: 300 + 20 x players for every server, of which Kura renews with 6 a player and leaves 10 a player to the game. Regions cost 2 a minute each, so players spread four regions apart (8 a player) take most of that; players gathered in shared regions take little.
- **Loading and releasing**: a load is one read and one write, a release one write, of the whole record; a player who walks into a region takes about a second (1.2 to 1.6 s between live servers when another server held it). A region released by a server that crashed waits out the lease, about 100 s at 30 s. Release a region a little after the last player left it, so that a player walking back and forth does not load it each time.

**Mining and placing blocks.** Mining a diamond ore gives a diamond in the player's record; placing a block takes one. The block and the item are in two records, so they must change together, at a cost a game can afford: players change many blocks a minute, and one trade is 2 x records + 2 writes. The pattern: **no record changes when a block is mined or placed**. The change and the item it gives or takes wait in a batch of the region, held by the server only and shown to the players at once; one trade commits the batch, the region and its players, every 30 seconds and before anything that needs it.

<!-- example: recipes/terrainRegions.mine -->
```luau
type Change = { cell: number, from: number, to: number }
type Pending = typeof(transactions.transact({})) -- what a trade returns
-- What changed in a region since its last commit: in no record yet, so no save holds it.
type Batch = {
    changes: { [number]: Change },
    gains: { [number]: { [string]: boolean } },
    spends: { [number]: { [string]: boolean } },
    commit: Pending?,
}
local batches: { [string]: Batch } = {}

local function blockOf(blocks: string, cell: number): number
    return tonumber((string.unpack("<I4", blocks, cell * 4 + 1))) or 0
end

local setBlocks = region.operation({
    name = "Region.set",
    run = function(data, changes: { Change }): (Region?, string?)
        local blocks = data.blocks
        for _, change in changes do
            if blockOf(blocks, change.cell) ~= change.from then
                return nil, "Changed"
            end
            local at = change.cell * 4
            blocks = string.sub(blocks, 1, at) .. string.pack("<I4", change.to) .. string.sub(blocks, at + 5)
        end
        return { blocks = blocks }, nil
    end,
})
local gain = bag.operation({
    name = "Bag.gain",
    run = function(data, items: { [string]: boolean }): (Bag?, string?)
        for item in items do
            if data.items[item] then
                return nil, "Already"
            end
            data.items[item] = true
        end
        return data, nil
    end,
})
local spend = bag.operation({
    name = "Bag.spend",
    run = function(data, items: { [string]: boolean }): (Bag?, string?)
        for item in items do
            if not data.items[item] then
                return nil, "NotThere"
            end
            data.items[item] = nil
        end
        return data, nil
    end,
})

-- The batch of a region, nil while its commit is on its way (about a second: try again).
local function batchOf(regionId: string): Batch?
    local batch: Batch = batches[regionId] or { changes = {}, gains = {}, spends = {}, commit = nil }
    batches[regionId] = batch
    return if batch.commit == nil then batch else nil
end

-- The block the players see: the batch over the record.
local function blockAt(regionId: string, cell: number): number?
    local held = regions.read(regionId, region)
    local change = batches[regionId] and batches[regionId].changes[cell]
    return if change ~= nil then change.to elseif held ~= nil then blockOf(held.blocks, cell) else nil
end

-- Mining: the block leaves the terrain and its item shows in the inventory, both only in the
-- batch. Placing: the same in reverse, with an item of the record. Never yield.
local function mine(userId: number, regionId: string, cell: number): boolean
    local block, batch = blockAt(regionId, cell), batchOf(regionId)
    if block == nil or block == 0 or batch == nil then
        return false
    end
    local change = batch.changes[cell]
    batch.changes[cell] = { cell = cell, from = if change ~= nil then change.from else block, to = 0 }
    batch.gains[userId] = batch.gains[userId] or {}
    batch.gains[userId][tostring(block)] = true
    return true
end

local function place(userId: number, regionId: string, cell: number, item: string): boolean
    local held, batch = players.read(userId, bag), batchOf(regionId)
    if blockAt(regionId, cell) ~= 0 or batch == nil or held == nil or not held.items[item] then
        return false
    end
    for _, other in batches do
        if other.spends[userId] and other.spends[userId][item] then
            return false -- placed already, not committed yet
        end
    end
    local change = batch.changes[cell]
    batch.changes[cell] = { cell = cell, from = if change ~= nil then change.from else 0, to = tonumber(item) or 0 }
    batch.spends[userId] = batch.spends[userId] or {}
    batch.spends[userId][item] = true
    return true
end

-- Every few seconds, and before any use of a mined item: the blocks and the items in ONE
-- trade, all or nothing. At most three players a batch (four records a trade). Never yields.
local function commit(regionId: string): Pending?
    local batch = batches[regionId]
    if batch == nil or batch.commit ~= nil then
        return if batch ~= nil then batch.commit else nil
    end
    local changes: { Change } = {}
    for _, change in batch.changes do
        table.insert(changes, change)
    end
    local steps = { transactions.step(regionId, setBlocks, changes) }
    for userId, items in batch.spends do
        table.insert(steps, transactions.step(userId, spend, items))
    end
    for userId, items in batch.gains do
        table.insert(steps, transactions.step(userId, gain, items))
    end
    local pending = transactions.transact(steps)
    batch.commit = pending
    -- Done or failed, the records now say it all: done, they hold the change; failed, the
    -- block is back in the terrain and the item never existed.
    pending.settled(function()
        batches[regionId] = nil
    end)
    return pending
end
```

**The hard part: the item between two commits.** The player holds the mined diamond at once and may use it: craft with it, give it, drop it, put it in a chest. Their record saves at every renewal on its own; if the diamond were in it, a save before the commit followed by a crash would keep the diamond while the region still holds the ore: a copy. With the pattern the diamond is in no record until its commit, so no save of any store, whatever its period, can hold it. A use of a mined item commits first, then acts on the record that now holds it; if the commit fails, the use is refused, the ore is back and the diamond never existed:

<!-- example: recipes/terrainRegions.use -->
```luau
-- Crafting, giving, dropping or putting in a chest an item mined since the last commit: the
-- commit first, then the use, on the record. Yields.
local function useAsync(userId: number, regionId: string, item: string, use: () -> boolean): boolean
    local batch = batches[regionId]
    local mined = batch ~= nil and batch.gains[userId] ~= nil and batch.gains[userId][item] == true
    if mined then
        local pending = commit(regionId)
        if pending == nil or not pending.awaitAsync().ok then
            return false
        end
    end
    return use()
end
```

- **What a crash loses**: the batch, whole, never half of it: the blocks come back, the items were never made. That is at most one commit period of mining, the same as the region's renewal period loses of anything else.
- **What it costs**, measured by `lune run mining -- cost` (writes a minute, renewals included, owner's periods, two regions held, one mined):

| Players mining one region | Commit every | Writes a minute | Of which mining |
|---|---|---|---|
| 1 | nobody mines | 17.6 | 0 |
| 1 | 30 s | 27.2 | 9.6 |
| 1 | 10 s | 48.0 | 30.4 |
| 3 | nobody mines | 31.0 | 0 |
| 3 | 30 s | 46.2 | 15.2 |
| 3 | 10 s | 76.6 | 45.6 |

  A commit every 30 s costs about 10 writes a minute for a region being mined, shared by the players mining it (one trade holds the region and up to three players): the 10 a player the game has. Every 10 s costs three times that. Commit every 30 s, at once before a use of a mined item, and before a player leaves or a region is released.
- **Proved** by the bench's `miningCommit`: 40 seeds, players that mine, place, use what they mined at once (craft, give, chest, drop), take items back, move between regions so regions load and release, all leave at once, servers that crash at any write, Unknown answers, shutdowns, and each store's renewal period drawn per seed: every block is in exactly one place at the end, its region or an item. The naive way, the item saved with the player and the block with the region, is caught on every seed ([bench](../bench.md#scenarios-of-the-mining-commit)).

### How many records a server can hold

Every record a server holds costs one write each renewal period (10 s, stretched to 20 s at most when the budget is short), and its release at shutdown one more. A server writes 60 + 40 x its players a minute, and BindToClose leaves 25 s. A game that holds a record per region with few players on the server runs out of both. **The rule: a server holds at most (60 + 40 x players) / 6 records renewed every 10 s, its players counted;** a record renewed every 30 s, such as a region, counts as a third of one. That is 10 with no player, 16 with one, 43 with five, 76 with ten, 143 with twenty. Under it, the bench measured no move refused and every record released at shutdown; past it, the renewals fall behind (moves of value are refused with `NotConfirmed`, the player keeps playing) and the shutdown leaves records locked.

Kura warns once per server when it is past the rule, and counts it (`records.overCapacity`). It counts every store of the server, a store of players and a store of worlds together, each record at its own `renewSeconds` (60 writes a minute divided by the period), against 60 + 40 x the players connected at that moment, and looks again when a load takes a record and when a periodic save waits for the budget, so players who leave can raise it. At 60 s the limit is 60 + 40 x players records, six times the one at 10 s. The warning refuses nothing.

Measured with `lune run transactions -- capacity` (a server holds the region records, renewed every 10 s, and its players, the players and the regions move coins and items, then the server shuts down; 3 seeds a pair, no injected fault, 2026-12-03):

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

## See problems during a playtest

<!-- example: recipes/seeProblems.connect -->
```luau
store.signals.problem.connect(function(problem)
    print(problem.kind, problem.key, problem.detail) -- SaveFailed  u1234567890  the save failed (...)
end)
```

Every save or trade problem of the server comes through this one signal: a save that failed, a session another server took, a corrupt record, a stuck trade. Each also prints one line in the server console, `[kura] SaveFailed mygame/u1234567890: the save failed (...)`, whether a listener is connected or not, so a playtest in Studio or on a live server shows them with no code at all. The event has `kind`, `id`, `store` and `key` (the data store and the key of the record, as `store.nameOf(id)` gives them), `detail` (one sentence), `transaction` (for a trade problem), `server` (the `JobId`) and `at`. Every kind, and what to do about it, is listed in [Problems](../reference/api.md#problems).

**Send them where you look.** With a few players, nobody has to report anything: forward each problem to a webhook, a Discord channel, your own server. Kura never calls an outside service itself; your code does, with a limit so that an outage does not flood the channel:

<!-- example: recipes/seeProblems.webhook -->
```luau
local HttpService = game:GetService("HttpService")
local WEBHOOK_URL = "https://example.com/your-webhook" -- yours: a Discord or Guilded webhook, your server
local PER_MINUTE = 10
local clock = os.time

local minute, sent = -1, 0
store.signals.problem.connect(function(problem)
    -- An outage brings a burst: ten a minute, then one line that says the rest is in the console.
    local thisMinute = math.floor(clock() / 60)
    if thisMinute ~= minute then
        minute, sent = thisMinute, 0
    end
    sent += 1
    local text = `{problem.kind} {problem.store}/{problem.key or "-"} on {problem.server}: {problem.detail}`
    if sent == PER_MINUTE + 1 then
        text = "more problems this minute: see the server console"
    elseif sent > PER_MINUTE then
        return
    end
    -- A listener never yields: the request goes in a thread of its own.
    task.spawn(function()
        pcall(HttpService.PostAsync, HttpService, WEBHOOK_URL, HttpService:JSONEncode({ content = text }))
    end)
end)
```

`HttpService` needs **Allow HTTP Requests** in the game settings. To count problems on a dashboard instead, send `problem.kind` as a custom event of `AnalyticsService` from the same listener. A trade problem comes once per record it concerns, each with its own key.

**Follow one player.** When a problem names a player, the [debug log](../reference/options.md#debug) of that player alone shows every step of their record (load, saves, release, trades), without the noise of the others:

<!-- example: recipes/seeProblems.trace -->
```luau
-- From an admin command or a live config: the debug log of one player, then off on its own.
local function tracePlayer(userId: number, minutes: number)
    store.setDebug(true, { userId })
    task.delay(minutes * 60, function()
        store.setDebug(false)
    end)
end
```

The time limit is yours: an admin command, or a value of your live config (`ConfigService`) that names the player and the minutes. `store.setDebug(true)` with no list traces every record again.

Resetting, erasing, repairing, exporting and restoring a record are for a tool, not the game: [Support tools](support-tools.md).

## Watch the flow of value

```lua
store.apply(userId, earn, 30) -- Coins.earn: 30 coins
-- ten seconds later the game has called, with the player and the balance after the change:
-- AnalyticsService:LogEconomyEvent(player, Source, "coins", 30, 30, "Gameplay", "Coins.earn")
```

A game with a million records cannot scan them all for duplicated coins, and does not have to. Every change of a valuable already goes through `signals.applied`: watch the **flows**, then look at the few players a flow points to. The event has what is needed: `id`, `operation`, `deltas` (the change of each declared valuable, negative when it left), `balances` (the amounts after), `origin` and `counterpart` ([Reacting to changes](reacting-to-changes.md#a-coin-log), [Signals](../reference/api.md#signals)).

**Count them on the dashboard.** Each change becomes an economy event of `AnalyticsService`: a source when value comes in, a sink when it goes out, with the currency (the name of the valuable), the amount, the balance after, a transaction type and a sku (here the operation). The Economy dashboard then shows, per currency and per hour, what the sources and the sinks are made of. A duplication is a source that no product, quest or trade explains:

<!-- example: recipes/watchValueFlow.flow -->
```luau
type Entry = {
    player: unknown,
    flow: unknown,
    currency: string,
    amount: number,
    ending: number,
    kind: string,
    sku: string,
}
local Players = game:GetService("Players")
local AnalyticsService = game:GetService("AnalyticsService")
-- The valuables to follow: five at most, the limit of the dashboard.
local CURRENCIES: { [string]: boolean } = { coins = true }
-- Where a change comes from, as a transaction type. Kura tells it in `origin`.
local KIND_OF_ORIGIN: { [string]: string } = {
    game = "Gameplay",
    receipt = "IAP", -- a developer product, granted
    credit = "Transfer", -- value that arrived from another record: a gift, a trade
    debit = "Transfer", -- value that left for another record
    restore = "Transfer", -- an item given back to its owner
    order = "Order", -- a support order, or a reward placed for an absent player
}
-- An operation of the game that says more than "Gameplay".
local KIND_OF_OPERATION: { [string]: string } = { ["Coins.spend"] = "Shop" }

-- Ten seconds of changes become one call per player, currency, direction, type and operation:
-- AnalyticsService takes 120 + 20 x players calls a minute, all event types together.
local pending: { [string]: Entry } = {}
local scheduled = false
local function flush()
    scheduled = false
    for key, entry in pending do
        pending[key] = nil
        -- The engine may refuse a call: the next ones go on.
        pcall(
            AnalyticsService.LogEconomyEvent,
            AnalyticsService,
            entry.player,
            entry.flow,
            entry.currency,
            entry.amount,
            entry.ending,
            entry.kind,
            entry.sku
        )
    end
end
game:BindToClose(flush)

-- After every operation that changed something, whoever asked for it and wherever it came from.
store.signals.applied.connect(function(event)
    local player = if type(event.id) == "number" then Players:GetPlayerByUserId(event.id) else nil
    if player == nil then
        return
    end
    for currency, delta in event.deltas do
        if not CURRENCIES[currency] or delta == 0 then
            continue
        end
        local gain = delta > 0
        local kind = KIND_OF_OPERATION[event.operation] or KIND_OF_ORIGIN[event.origin]
        local key = `{event.id}/{currency}/{gain}/{kind}/{event.operation}`
        local entry = pending[key]
        if entry == nil then
            local created: Entry = {
                player = player,
                flow = if gain then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
                currency = currency,
                amount = 0,
                ending = 0,
                kind = kind,
                sku = event.operation, -- one per operation: the dashboard keeps 100
            }
            pending[key] = created
            entry = created
        end
        entry.amount += math.abs(delta) -- always positive: the flow gives the direction
        entry.ending = event.balances[currency] -- the balance after the last change summed in this call
        if not scheduled then
            scheduled = true
            task.delay(10, flush)
        end
    end
end)
```

What the calls give, and what to know before using them:

- `origin` becomes the transaction type: `game` is `Gameplay` (or what `KIND_OF_OPERATION` says for an operation), `receipt` is `IAP`, `credit`, `debit` and `restore` are `Transfer`, `order` is `Order`. Over a long time the `Transfer` sources and sinks of a currency are about equal, since a gift or a trade takes from one player what it gives to another: a currency whose `Transfer` sources exceed its sinks creates value.
- The call is `LogEconomyEvent(player, flowType, currencyType, amount, endingBalance, transactionType, itemSku, customFields?)`, from a server script of a **published** game only: nothing is sent from Studio or from a client. `amount` is positive and the direction is `Enum.AnalyticsEconomyFlowType.Source` or `Sink`. A transaction type is the `Name` of an `Enum.AnalyticsEconomyTransactionType` item, or a string of yours.
- The dashboard keeps **5 currencies** (the class reference says 5, the event types page says 10: plan for 5), **20 transaction types** and **100 skus**; past that, new values are grouped as `Other`. The recipe uses 5 transaction types and one sku per operation of the game, so keep the operations that move value few.
- All the `AnalyticsService` calls of a server share **120 + 20 x players calls a minute**. That is why the recipe sums ten seconds of changes into one call per player, currency, direction, type and operation, and sends what is left when the server closes (`BindToClose`). The `ending` of a call is the balance after the last change it sums.
- A change is sent for a player of this server. A record that is not a player (a world) has no `Player`, so nothing is sent for it.
- Only an **operation** produces an `applied` event: a plain `update` that adds value does not. Earn through operations, as the setup does. `slice.changed` hears the updates too (its `operation` is `nil`), if you cannot.

**Be told at once.** The dashboard shows a trend; an alarm tells a person while it happens. This one adds up what each player gains per currency over a sliding hour, from the same event. Above a limit the game chooses, it prints one `warn` and sends one webhook line, through the same limit as [See problems during a playtest](#see-problems-during-a-playtest), with where the value came from:

<!-- example: recipes/watchValueFlow.alarm -->
```luau
type Source = { name: string, amount: number }
type Window = { minutes: { [number]: { [string]: number } }, alarmedAt: number? }
local HttpService = game:GetService("HttpService")
local WEBHOOK_URL = "https://example.com/your-webhook" -- yours: a Discord or Guilded webhook, your server
local PER_MINUTE = 10
-- Yours, per currency: more than a player can really gain in an hour.
local LIMIT_PER_HOUR: { [string]: number } = { coins = 50000 }
local clock = os.time

-- The console always, the webhook ten a minute at most: the path of the problem signal.
local minute, sent = -1, 0
local function tell(text: string)
    warn(text)
    local thisMinute = math.floor(clock() / 60)
    if thisMinute ~= minute then
        minute, sent = thisMinute, 0
    end
    sent += 1
    if sent == PER_MINUTE + 1 then
        text = "more alarms this minute: see the server console"
    elseif sent > PER_MINUTE then
        return
    end
    task.spawn(function()
        pcall(HttpService.PostAsync, HttpService, WEBHOOK_URL, HttpService:JSONEncode({ content = text }))
    end)
end

-- The three biggest sources, as "Coins.earn (game) 30000, Coins.receive (credit from ...) 25000".
local function biggest(sources: { [string]: number }): string
    local list: { Source } = {}
    for name, amount in sources do
        table.insert(list, { name = name, amount = amount })
    end
    table.sort(list, function(a: Source, b: Source)
        return a.amount > b.amount
    end)
    local parts: { string } = {}
    for index = 1, math.min(3, #list) do
        parts[index] = `{list[index].name} {list[index].amount}`
    end
    return table.concat(parts, ", ")
end

-- Per player and currency, the gains of each minute of the last hour, by source.
local windows: { [Kura.Id]: { [string]: Window } } = {}
store.signals.applied.connect(function(event)
    for currency, delta in event.deltas do
        local limit = LIMIT_PER_HOUR[currency]
        if limit == nil or delta <= 0 then
            continue
        end
        local ofPlayer: { [string]: Window } = windows[event.id] or {}
        windows[event.id] = ofPlayer
        local window: Window = ofPlayer[currency] or { minutes = {} }
        ofPlayer[currency] = window
        local thisMinute = math.floor(clock() / 60)
        local from = if event.counterpart ~= nil then ` from {event.counterpart}` else ""
        local source = `{event.operation} ({event.origin}{from})`
        local bucket: { [string]: number } = window.minutes[thisMinute] or {}
        window.minutes[thisMinute] = bucket
        bucket[source] = (bucket[source] or 0) + delta

        -- The sum of the last hour; older minutes are forgotten.
        local total = 0
        local sources: { [string]: number } = {}
        for at, bySource in window.minutes do
            if at <= thisMinute - 60 then
                window.minutes[at] = nil
                continue
            end
            for name, amount in bySource do
                total += amount
                sources[name] = (sources[name] or 0) + amount
            end
        end
        -- One alarm per player and currency in an hour, not one per change above the limit.
        local alarmedAt = window.alarmedAt
        if total > limit and (alarmedAt == nil or alarmedAt <= thisMinute - 60) then
            window.alarmedAt = thisMinute
            tell(`{event.id} gained {total} {currency} in the last hour (limit {limit}): {biggest(sources)}`)
        end
    end
end)
-- A player who leaves takes their windows with them.
store.signals.released.connect(function(id)
    windows[id] = nil
end)
```

A line reads `1234567890 gained 55000 coins in the last hour (limit 50000): Coins.earn (game) 30000, Coins.receive (credit from <record>) 25000`: the operation, the `origin` and, for value that came from another record, that record (`counterpart`). One alarm per player and currency each hour, not one per change.

**Look at the suspect.** The alarm names a few players among thousands. Their coins now, wherever they play, come from one read of their key (`viewAsync`, nothing written, seconds behind a player who is on another server), and their last trades from another (`transactions.listAsync`, with `transactions` your [trades module](../modules/trades.md#the-calls)):

<!-- example: recipes/watchValueFlow.check -->
```luau
type Suspect = { balance: number, heldElsewhere: boolean, trades: { string } }
-- The suspect named by an alarm: their coins now and their last trades, from reads of their
-- key, nothing written, wherever they play.
local function checkSuspect(userId: number): Suspect?
    local view = store.viewAsync(userId)
    if not view.ok or not view.value.exists then
        return nil
    end
    local data = view.value.read(coins)
    if data == nil then
        return nil
    end
    -- The trades the record remembers, the oldest first: "<trade id> applied" or "aborted".
    local trades: { string } = {}
    local listed = transactions.listAsync(userId)
    if listed.ok then
        for _, trade in listed.value.resolved do
            table.insert(trades, `{trade.id} {trade.outcome}`)
        end
    end
    return { balance = data.balance, heldElsewhere = view.value.held, trades = trades }
end
```

A record remembers its last 20 trades (`outcomesKept`), each with its id and whether it applied, not when nor with whom: a trade id names the server that ran it (`<job id>.<n>`), and the other player's own list holds the same id.

Then decide whether the gain was real, from what the line says:

- `receipt (IAP)`: compare with the purchases of that player in Roblox's own records. No purchase, no source.
- `credit from <record>`: the other player must have lost the same amount at the same time. Look at them with `viewAsync` too; if the sender kept what they sent, the value was duplicated, and the receiver is only where it shows.
- `game` and an operation of yours: could a player earn that much in an hour by design (a farm, an event)? An amount far above what the best honest player earns points to a reward that can be repeated, or to a duplication that ends in this operation.
- `order`: a support order or a reward placed for an absent player; the order's own log says who placed it.

[`store.exportAsync(userId)`](../reference/api.md#storeexportasync) gives every slice of the suspect as stored, for a closer look at an inventory or a second currency. Putting a player right (taking the coins back, restoring a version) is for a tool, not the game: [Support tools](support-tools.md).
