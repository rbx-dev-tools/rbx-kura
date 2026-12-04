# Cheat sheet

The calls a game uses most, each with a line that says what it does. Every block runs as one server script in the tests of the library. `player` is a Player, `userId` its `UserId`, and `friend` another player. The [getting started](getting-started.md) page builds a game with them step by step.

## The smallest complete game

A whole server Script: load each player, show their coins, earn and spend them.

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

Kura.bindPlayers(store) -- loads each player who joins, saves when they leave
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

## Declare your data

<!-- example: cheatsheet/calls.setup -->
```luau
local store = Kura.createStore({ storeName = "mygame" }) -- one store for the whole game

type Coins = { balance: number }
local coins = store.slice<<Coins>>({
    key = "coins", -- one part of every player's data
    default = { balance = 0 }, -- what a new player starts with
    -- what a player can buy, trade or lose
    valuables = {
        coins = function(data)
            return data.balance
        end,
    },
})

local earn = coins.operation({ -- a named change
    name = "Coins.earn",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})

local spend = coins.operation({ -- a change that can say no
    name = "Coins.spend",
    run = function(data, price: number): (Coins?, string?)
        if data.balance < price then
            return nil, "NotEnough"
        end
        data.balance -= price
        return data, nil
    end,
})

local settings = store.slice({ key = "settings", default = { music = true } })
```

Pages: [Slices and operations](concepts/operations.md), [Declare what has value](getting-started.md#declare-what-has-value).

## Turn on modules

<!-- example: cheatsheet/calls.modules -->
```luau
local receipts = Receipts.create(store) -- developer products
receipts.handle(1234567890, earn, function() -- product 1234567890 runs `earn` with 500
    return 500
end)

local inbox = Inbox.create(store) -- gifts to any player, online or not
local giftCoins = inbox.transfer({ name = "Coins.gift", debit = spend, credit = earn })
```

`Receipts` and `Inbox` are required like the core, `require(ServerStorage.Packages.Receipts)`. Every module is created the same way, `<Module>.create(store, ...)`, before any player is loaded: `Gifts.create(store, receipts, inbox)`, `Orders.create`, `Shared.create`, `Transactions.create`. Pages: [Modules](concepts/modules.md), [Receipts](modules/receipts.md), [Gifts](modules/transfers.md).

## Players

<!-- example: cheatsheet/calls.players -->
```luau
Kura.bindPlayers(store, { -- load on join, save on leave
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

store.observe(function(id) -- once per loaded player
    print("loaded", id)
    return function() -- when their session ends
        print("gone", id)
    end
end)

local session = store.waitForLoadAsync(userId, 30) -- yields until the player is loaded
```

Pages: [Sessions](concepts/sessions.md), [Reading data](guides/reading-data.md).

## Change data

<!-- example: cheatsheet/calls.change -->
```luau
local earned = store.apply(userId, earn, 10) -- { ok = true, data = { balance = 10 } }
local spent = store.apply(userId, spend, 99) -- { ok = false, reason = "Refused", detail = "NotEnough" }

local both = store.applyAll({ -- all or nothing
    store.step(userId, earn, 5),
    store.edit(userId, settings, function(data: { music: boolean })
        data.music = not data.music
        return data
    end),
})

settings.update(userId, function(data) -- a plain change, no name
    data.music = not data.music
    return data
end)
```

Pages: [Slices and operations](concepts/operations.md), [Reasons](reference/reasons.md) for every `reason`.

## Read data

<!-- example: cheatsheet/calls.read -->
```luau
local now = store.read(userId, coins) -- { balance = 15 }, or nil when not loaded

local stop = coins.observe(function(id, data) -- now for every loaded player, then at each change
    print(id, data.balance)
end)

coins.changed(function(id, new, old) -- at each change only
    print(id, old.balance, "->", new.balance)
end)
```

Page: [Reading data](guides/reading-data.md).

## Move value

<!-- example: cheatsheet/calls.value -->
```luau
local can = store.canMoveValue(userId) -- false for a moment while saves fail

inbox.send(userId, friend.UserId, giftCoins, 5) -- 5 coins leave now, arrive exactly once

local answer = receipts.processAsync(receiptInfo) -- "PurchaseGranted" once the grant is saved
```

Pages: [When value can move](concepts/moving-value.md), [Receipts](modules/receipts.md), [Gifts](modules/transfers.md).

## Saving

<!-- example: cheatsheet/calls.saving -->
```luau
store.beforeSave(function(id, last, reason) -- before each save; `last` for the final one
    if last then
        print(id, "leaves:", reason)
    end
end)

local saved = store.saveAsync(userId) -- "Saved", "NotOwned", "Failed" or "Unknown"

store.signals.problem.connect(function(problem) -- every save or trade problem, also printed
    print(problem.kind, problem.key, problem.detail) -- "SaveFailed", "u1234567890", "..."
end)
```

Saves happen on their own every few seconds and when a player leaves: `saveAsync` is for a moment that matters. Page: [Sessions](concepts/sessions.md#saves). Every problem, and how to see them during a playtest: [Problems](reference/api.md#problems).

## Change how data is stored

<!-- example: cheatsheet/formats.formats -->
```luau
type Spawn = { position: Vector3 }
local spawn = store.slice<<Spawn>>({
    key = "spawn",
    default = { position = Vector3.new(0, 5, 0) },
    serializer = { -- a Roblox type in a slice: how to save it and load it back
        serialize = function(value: Spawn): unknown
            return { value.position.X, value.position.Y, value.position.Z }
        end,
        deserialize = function(stored: unknown): Spawn
            local p = stored :: { number }
            return { position = Vector3.new(p[1], p[2], p[3]) }
        end,
    },
})

type Coins = { balance: number }
local coins = store.slice<<Coins>>({
    key = "coins",
    default = { balance = 0 },
    migrations = { -- run once per player, at their first load with this build
        {
            label = "goldIsBalance",
            up = function(old: { gold: number })
                return { balance = old.gold }
            end,
        },
    },
})
```

Pages: [Saving Roblox types](guides/roblox-serializers.md), [Migrations](guides/migrations.md), [Deploying a format change](guides/deploying-a-format-change.md).

## Studio and test places

<!-- example: cheatsheet/formats.options -->
```luau
local store = Kura.createStore({
    storeName = if isTestPlace then "mygame-test" else "mygame", -- a test place keeps its own data
    storage = if isStudio then "readOnly" else "auto", -- Studio reads the live data and never writes it
})

local where = store.storage() -- "roblox", or "memory" in Studio without access
local reset = store.resetAsync(userId) -- this player back to the defaults: { ok = true, value = "Saved" }
```

Pages: [Testing and resetting](guides/studio-and-testing.md), [Options](reference/options.md).
