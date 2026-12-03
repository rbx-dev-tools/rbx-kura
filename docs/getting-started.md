# Getting started

This page builds a small game, one step at a time. Players earn coins, buy a sword with them, buy more coins with Robux, and give coins to each other. Each step adds a few lines to one server script, and each step works on its own: you can stop after any of them.

Every script on this page is run by the tests of the library at every change, so what you copy works.

!!! warning "Before 1.0"
    No game with real players runs on the library yet. Start with a game in development. The [status table](https://github.com/rbx-dev-tools/rbx-kura#status) says what is ready.

## 1. Install

Follow [Installation](installation.md) first: its `pesde.toml` lists the three packages this page uses (`Kura`, `Receipts` and `Inbox`), and its Rojo project puts them in ServerStorage under the name `Packages`. Every script below requires them from there, as `require(ServerStorage.Packages.Kura)`.

The library runs on the server only. A client never writes its own data.

How to read the steps: the answer of a call is written next to it, and **Stored** shows the part of the player's data store key a step changed, as JSON (`data` holds your slices, `meta` what the library keeps beside them; the rest of `meta` is left out). The [cheat sheet](cheat-sheet.md) lists every call of this page on one screen.

## 2. Your first saved value

Create a Script in ServerScriptService and paste this into it:

<!-- example: tutorial/firstScript -->
```luau
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)

local store = Kura.createStore({ storeName = "mygame" })

local coins = store.slice({ key = "coins", default = { balance = 0 } })

local earn = coins.operation({
    name = "Coins.earn",
    run = function(data, amount: number)
        data.balance += amount
        return data, nil
    end,
})

Kura.bindPlayersAsync(store, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

-- The leaderboard: each loaded player's coins, then each change.
coins.observe(function(id, data)
    local player = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
    if player == nil then
        return
    end
    local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
    stats.Name, stats.Parent = "leaderstats", player
    local shown = stats:FindFirstChild("Coins") or Instance.new("IntValue")
    shown.Name, shown.Value, shown.Parent = "Coins", data.balance, stats
end)

while true do
    task.wait(60)
    for _, player in Players:GetPlayers() do
        store.apply(player.UserId, earn, 10)
    end
end
```

Press Play and wait a minute: the leaderboard shows 10 coins, then 20. Stop, press Play again: the coins are still there.

Each minute, `store.apply(player.UserId, earn, 10)` answers `{ ok = true, data = { balance = 20 } }`: `data` is the slice as the operation left it.

=== "Stored for a new player"

    ```json
    { "data": { "coins": { "balance": 0 } } }
    ```

=== "Stored after two minutes"

    ```json
    { "data": { "coins": { "balance": 20 } } }
    ```

!!! note "In Studio"
    Data stores need a published place with *Enable Studio Access to API Services* turned on (Game Settings, Security). Without it, the library keeps the data in memory for the session and says so once in the output. [Testing and resetting](guides/studio-and-testing.md) shows how to keep your tests apart from your live data.

### What just happened

- **`createStore`** creates the store of your game. `storeName` is the name of its data store, used as is. A new name starts every player from empty data: that is how you reset everything before release.
- **A slice** is one part of a player's data, owned by one feature: here the coins. It has a key and a default. A new player starts with the default, `{ balance = 0 }`. A slice holds numbers, strings, booleans and tables of them; for a `Vector3` or another Roblox type, see [Saving Roblox types](guides/roblox-serializers.md).
- **An operation** is a named change of a slice. Its `run` function gets a copy of the current data, changes it and returns it. Change that table, never build a new one: a field you add to the default later would be missing from it, and the call would answer `Invalid`. It must not wait, and it must not read anything but its arguments: the library may run it twice to check it. `store.apply(player.UserId, earn, 10)` runs it on one player, at once, in memory; the library saves a few seconds later. [Slices and operations](concepts/operations.md) shows both in detail.
- **`bindPlayersAsync`** loads the data of each player who joins and saves it when they leave. While a server holds a player's data, no other server can change it. If the data cannot be loaded, or another server takes the player over, the player is sent away with the message you gave.
- **`coins.observe`** calls your function with the coins of every player loaded, at once, then after every change. The leaderboard is built the first time and updated after that; Roblox removes it with the `Player`.
- **When the server shuts down**, the library saves every player. There is nothing to write.

## 3. An inventory and a shop

Add an inventory and two operations after `earn`, before `bindPlayersAsync`. Every slice and every operation must exist before the first player is loaded.

<!-- example: tutorial/shop.shop -->
```luau
type Inventory = { items: { [string]: boolean } }
local inventory = store.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

local spend = coins.operation({
    name = "Coins.spend",
    run = function(data, price: number): ({ balance: number }?, string?)
        if not (price > 0) or data.balance < price then
            return nil, "NotEnough"
        end
        data.balance -= price
        return data, nil
    end,
})

local addItem = inventory.operation({
    name = "Inventory.add",
    run = function(data, item: string): (Inventory?, string?)
        if data.items[item] then
            return nil, "AlreadyOwned"
        end
        data.items[item] = true
        return data, nil
    end,
})
```

An operation can say no: it returns `nil` instead of new data, and a second value that says why. Such an operation states what it returns, as in `: ({ balance: number }?, string?)`. `<<Inventory>>` names the type of the slice, so the default `{ items = {} }` is not read as an empty table. `run` gets a copy, never the saved value, so `addItem` and `spend` change it and return it.

Now the shop. Put a Part named `Shop` in Workspace with a ProximityPrompt inside, and a RemoteEvent named `ShopMessage` in ReplicatedStorage. Add `local ReplicatedStorage = game:GetService("ReplicatedStorage")` at the top, and this after the leaderboard code:

<!-- example: tutorial/shop.buy -->
```luau
local SWORD_PRICE = 100
local ShopMessage = ReplicatedStorage.ShopMessage

workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
    local result = store.applyAll({
        store.step(player.UserId, spend, SWORD_PRICE),
        store.step(player.UserId, addItem, "Sword"),
    })
    if result.ok then
        ShopMessage:FireClient(player, "You bought a sword!")
    end
end)
```

The message shows on the player's screen with this LocalScript in StarterPlayerScripts:

<!-- example: tutorial/shopClient -->
```luau
local ShopMessage = game:GetService("ReplicatedStorage"):WaitForChild("ShopMessage")

ShopMessage.OnClientEvent:Connect(function(text: string)
    game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Shop", Text = text })
end)
```

`applyAll` runs several operations together: the coins go down and the sword comes in, or nothing changes at all. A player who cannot pay gets no sword, and a player who already has one keeps their coins.

A player with 120 coins gets `{ ok = true, value = {}, data = { { balance = 20 }, { items = { Sword = true } } } }`: `data` holds the slice each step left. A player with 40 gets `{ ok = false, reason = "Refused", detail = "NotEnough", step = { index = 1, ... } }`, and nothing is stored.

=== "Stored before buying"

    ```json
    { "data": { "coins": { "balance": 120 }, "inventory": { "items": {} } } }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 20 }, "inventory": { "items": { "Sword": true } } } }
    ```

## 4. Sell coins for Robux

Create a developer product in the Creator Hub and note its id. The **receipts** module handles purchases. Add `local Receipts = require(ServerStorage.Packages.Receipts)` at the top, and create it right after `createStore`:

<!-- example: tutorial/robux.receipts -->
```luau
local receipts = Receipts.create(store)
```

Tell it which operation a product runs, and with what. With the other declarations, before `bindPlayersAsync`:

<!-- example: tutorial/robux.product -->
```luau
local COINS_PRODUCT = 1234567890 -- the id of your developer product
receipts.handle(COINS_PRODUCT, earn, function()
    return 500
end)
```

Give Roblox the function that processes purchases. Add `local MarketplaceService = game:GetService("MarketplaceService")` at the top, and this after `bindPlayersAsync`:

<!-- example: tutorial/robux.process -->
```luau
MarketplaceService.ProcessReceipt = function(receiptInfo)
    return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
        then Enum.ProductPurchaseDecision.PurchaseGranted
        else Enum.ProductPurchaseDecision.NotProcessedYet
end
```

`receipts.processAsync(receiptInfo)` answers `"PurchaseGranted"` once the grant is saved, or `"NotProcessedYet"` when Roblox should ask again later.

??? note "What the key holds"

    === "Stored before the purchase"

        ```json
        { "data": { "coins": { "balance": 20 } } }
        ```

    === "Stored after"

        ```json
        { "data": { "coins": { "balance": 520 } }, "meta": { "receipts": { "a1b2c3": 1 } } }
        ```

`meta.receipts` keeps the `PurchaseId` of each purchase granted (here `"a1b2c3"`), with its order of arrival. A purchase is never lost and never granted twice. The coins and the id of the purchase are saved together, and Roblox hears that the purchase went through only once that save has landed. If anything fails before that, Roblox asks again later, on this server or another, and the library knows from the saved id whether it was already granted.

## 5. Gift coins to another player

A gift takes coins from one player and gives them to another, who may be on this server, on another server, or offline. Before coins leave a player, tell the library they are worth something.

### Declare what has value

Replace the line that creates `coins` with these:

<!-- example: tutorial/gifts.valuables -->
```luau
type Coins = { balance: number }
local coins = store.slice<<Coins>>({
    key = "coins",
    default = { balance = 0 },
    valuables = {
        coins = function(data)
            return data.balance
        end,
    },
})
```

`valuables` names what a player can buy, trade or lose. It is optional, and here is what it changes for the coins:

- **Spending is refused while the server is unsure it still holds the player**, for example for a moment while a save has not landed or the player is changing server. The call answers `NotConfirmed` and nothing changes. This is what stops a gift from copying coins when two servers disagree for a moment. Earning is never refused.
- **A plain `update` that lowers the coins is an error** in Studio and in tests (in a live game it is applied and reported). Coins leave through an operation, which has a name the logs can show.
- **The audit module counts them**: every operation reports how many coins it moved and the balance after, under the name `coins`.

The one rule: put in `valuables` what a player can spend, trade or lose, and nothing else. A setting or a quest flag stays out. The sword stays out too: this game never takes it from a player. Once your game lets players sell, trade or lose items, give the inventory its own valuable. A valuable gives a number (an amount, like coins) or a set of ids (unique items, such as numbered pets). `<<Coins>>` names the type of the slice, so `data` is typed in those functions. `valuables` adds nothing to the key: the stored coins stay `{ "balance": 20 }`. It only changes what the library checks.

### Send the gift

The **inbox** module carries the gift. Add `local Inbox = require(ServerStorage.Packages.Inbox)` at the top, and create it next to `receipts`:

<!-- example: tutorial/gifts.inbox -->
```luau
local inbox = Inbox.create(store)
```

A gift is two operations: one takes the coins from the sender, the other gives them to the receiver, and both get the same arguments. You have them already: `spend` takes, `earn` gives. Add this before `bindPlayersAsync`:

<!-- example: tutorial/gifts.transfer -->
```luau
local giftCoins = inbox.transfer({ name = "Coins.gift", debit = spend, credit = earn })
```

The client asks for a gift through a RemoteEvent named `GiftCoins` in ReplicatedStorage. Anything a client sends can be wrong or made up, so check all of it before the library sees it. `spend` refuses an amount the sender does not have.

<!-- example: tutorial/gifts.send -->
```luau
-- A whole, positive number: a client can send text, a fraction, a negative number or NaN.
local function isCount(value: unknown): boolean
    return type(value) == "number" and value > 0 and value % 1 == 0
end

ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId: unknown, amount: unknown)
    -- A user id is a whole number. Its sign is not checked here: the test players of Studio
    -- have negative ids, and the library refuses those on a live server.
    if type(toUserId) ~= "number" or toUserId % 1 ~= 0 or not isCount(amount) then
        return
    end
    -- Does this account exist? A player of this server does; for others only Roblox knows,
    -- and asking waits.
    local found = Players:GetPlayerByUserId(toUserId) ~= nil
        or pcall(function()
            return Players:GetNameFromUserIdAsync(toUserId)
        end)
    if found then
        inbox.send(player.UserId, toUserId, giftCoins, amount)
    end
end)
```

The library refuses a recipient id that no player can have (`Invalid`), but it cannot know whether an account exists without waiting, so ask Roblox with `GetNameFromUserIdAsync`, or only let players pick people they met in your game. **A gift to an account that never plays your game waits in that account's key, for good**: the coins have left the sender and they do not come back by themselves.

The coins leave the sender at once. They reach the receiver exactly once: right away if the receiver is on this server, or when their data is next loaded, wherever that is. `inbox.send` answers a handle of the gift: `gift.status()` is `"pending"` while it is on its way and `"done"` once delivered, and `gift.result()` then answers `{ ok = true }`.

A gift of 30 coins to a player who is offline:

??? note "What the two keys hold"

    === "Sender, stored"

        ```json
        { "data": { "coins": { "balance": 70 } }, "meta": { "sent": { "player/u3": 1800000001000 } } }
        ```

    === "Receiver, stored while offline"

        ```json
        {
          "data": {},
          "meta": {
            "inbox": {
              "player/u1#1800000001000": {
                "operation": "Coins.earn",
                "args": 30,
                "amounts": { "coins": 30 },
                "after": 0
              }
            }
          }
        }
        ```

    === "Receiver, after their next load"

        ```json
        { "data": { "coins": { "balance": 30 } }, "meta": { "applied": { "player/u1": 1800000001000 } } }
        ```

The sender's `meta.sent` and the receiver's `meta.applied` keep the number of the last gift between the two players (here `1800000001000`), which is how a gift is never applied twice. The gift waits in the receiver's `meta.inbox` until their data is loaded, and `Coins.earn` then runs on it.

## 6. When the shop says no

Every call that can fail answers a result: `{ ok = true, ... }`, or `{ ok = false, reason = ... }`. A shop meets three reasons:

- **`Refused`**: an operation of yours said no. `result.detail` is the string it refused with: here `"NotEnough"` or `"AlreadyOwned"`.
- **`NotConfirmed`**: for a moment, this server cannot be sure it still holds the player's data, so nothing of value may leave. Ask the player to try again.
- **`NotLoaded`**: the player's data is not loaded yet, or is gone.

`reason` is the library's word, never one of your strings: yours is in `detail`. `NotConfirmed` and `Busy` mean the player can try again in a moment; [Reasons](reference/reasons.md) says what every other one asks for.

Replace the shop handler of step 3 with this one:

<!-- example: tutorial/refusals.buy -->
```luau
workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
    local result = store.applyAll({
        store.step(player.UserId, spend, SWORD_PRICE),
        store.step(player.UserId, addItem, "Sword"),
    })
    if result.ok then
        ShopMessage:FireClient(player, "You bought a sword!")
    elseif result.reason == "Refused" then
        -- `detail` is the string your operation refused with.
        local why = result.detail
        ShopMessage:FireClient(
            player,
            if why == "NotEnough" then `You need {SWORD_PRICE} coins.` else "You have a sword already."
        )
    elseif result.reason == "NotConfirmed" or result.reason == "Busy" then
        ShopMessage:FireClient(player, "The shop is busy for a moment. Try again.")
    else
        ShopMessage:FireClient(player, "You cannot buy right now.")
    end
end)
```

Every reason is listed with what to do in [Reasons](reference/reasons.md).

## 7. A setting

Not everything is value. A setting, such as music on or off, has no `valuables` and is changed with a plain `update` instead of an operation. Add the slice with the others, before `bindPlayersAsync`:

<!-- example: tutorial/settings.slice -->
```luau
local settings = store.slice({ key = "settings", default = { music = true } })
```

The client turns the music on or off through a RemoteEvent `ToggleMusic`, and reads its settings through a RemoteFunction `GetSettings`, both in ReplicatedStorage:

<!-- example: tutorial/settings.remotes -->
```luau
ReplicatedStorage.ToggleMusic.OnServerEvent:Connect(function(player)
    settings.update(player.UserId, function(data)
        data.music = not data.music
        return data
    end)
end)

ReplicatedStorage.GetSettings.OnServerInvoke = function(player)
    return store.read(player.UserId, settings)
end
```

After one `ToggleMusic`, `GetSettings` answers `{ music = false }`, and the key holds:

```json
{ "data": { "settings": { "music": false } } }
```

`update` works like an operation with no name: it gets a copy of the data and returns the new data. `read` answers the data of a player, or `nil` when it is not loaded. Neither waits. The data `read` gives you is frozen: change it through `update`, never in place. [Reading data](guides/reading-data.md) covers every way to read, including a player who is not on this server.

## The whole script

Every step put together, as the tests of the library run it:

??? example "The complete server script"
    <!-- example: tutorial/settings -->
    ```luau
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local ServerStorage = game:GetService("ServerStorage")
    local Kura = require(ServerStorage.Packages.Kura)
    local Inbox = require(ServerStorage.Packages.Inbox)
    local Receipts = require(ServerStorage.Packages.Receipts)

    local store = Kura.createStore({ storeName = "mygame" })
    local receipts = Receipts.create(store)
    local inbox = Inbox.create(store)

    type Coins = { balance: number }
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

    type Inventory = { items: { [string]: boolean } }
    local inventory = store.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if not (price > 0) or data.balance < price then
                return nil, "NotEnough"
            end
            data.balance -= price
            return data, nil
        end,
    })

    local addItem = inventory.operation({
        name = "Inventory.add",
        run = function(data, item: string): (Inventory?, string?)
            if data.items[item] then
                return nil, "AlreadyOwned"
            end
            data.items[item] = true
            return data, nil
        end,
    })

    local COINS_PRODUCT = 1234567890 -- the id of your developer product
    receipts.handle(COINS_PRODUCT, earn, function()
        return 500
    end)

    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = spend, credit = earn })

    local settings = store.slice({ key = "settings", default = { music = true } })

    Kura.bindPlayersAsync(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return if receipts.processAsync(receiptInfo) == "PurchaseGranted"
            then Enum.ProductPurchaseDecision.PurchaseGranted
            else Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- The leaderboard: each loaded player's coins, then each change.
    coins.observe(function(id, data)
        local player = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
        if player == nil then
            return
        end
        local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        stats.Name, stats.Parent = "leaderstats", player
        local shown = stats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name, shown.Value, shown.Parent = "Coins", data.balance, stats
    end)

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = store.applyAll({
            store.step(player.UserId, spend, SWORD_PRICE),
            store.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        elseif result.reason == "Refused" then
            -- `detail` is the string your operation refused with.
            local why = result.detail
            ShopMessage:FireClient(
                player,
                if why == "NotEnough" then `You need {SWORD_PRICE} coins.` else "You have a sword already."
            )
        elseif result.reason == "NotConfirmed" or result.reason == "Busy" then
            ShopMessage:FireClient(player, "The shop is busy for a moment. Try again.")
        else
            ShopMessage:FireClient(player, "You cannot buy right now.")
        end
    end)

    -- A whole, positive number: a client can send text, a fraction, a negative number or NaN.
    local function isCount(value: unknown): boolean
        return type(value) == "number" and value > 0 and value % 1 == 0
    end

    ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId: unknown, amount: unknown)
        -- A user id is a whole number. Its sign is not checked here: the test players of Studio
        -- have negative ids, and the library refuses those on a live server.
        if type(toUserId) ~= "number" or toUserId % 1 ~= 0 or not isCount(amount) then
            return
        end
        -- Does this account exist? A player of this server does; for others only Roblox knows,
        -- and asking waits.
        local found = Players:GetPlayerByUserId(toUserId) ~= nil
            or pcall(function()
                return Players:GetNameFromUserIdAsync(toUserId)
            end)
        if found then
            inbox.send(player.UserId, toUserId, giftCoins, amount)
        end
    end)

    ReplicatedStorage.ToggleMusic.OnServerEvent:Connect(function(player)
        settings.update(player.UserId, function(data)
            data.music = not data.music
            return data
        end)
    end)

    ReplicatedStorage.GetSettings.OnServerInvoke = function(player)
        return store.read(player.UserId, settings)
    end

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            store.apply(player.UserId, earn, 10)
        end
    end
    ```

## Before you release

Set up Roblox's native alerts ([documentation](https://create.roblox.com/docs/production/analytics/alerts)): in the Creator Hub, **Configure > Alerts**, with a webhook, on the data store metrics (requests, errors, storage). They need no code, and they see what the game cannot report itself: a server that crashed, a data store that fails everywhere at once.

## Next

- [Migrations](guides/migrations.md): add a field, rename one, or reshape your data after release.
- [Reading data](guides/reading-data.md): read, observe, and look at a player who is offline.
- [Testing and resetting](guides/studio-and-testing.md): data in memory, real data read only, a fresh start on a test place.
- [Recipes](guides/recipes.md): daily rewards, leaderboards, teleports and more, each in a few lines.
- [Cheat sheet](cheat-sheet.md): the calls of this page, and the others a game uses most, on one screen.
- [Sessions](concepts/sessions.md), [Slices and operations](concepts/operations.md) and [When value can move](concepts/moving-value.md): how it works.
- [Saving Roblox types](guides/roblox-serializers.md): a `Vector3` or a `CFrame` in a slice.
- [API](reference/api.md), [Options](reference/options.md) and [Reasons](reference/reasons.md): everything, listed.
