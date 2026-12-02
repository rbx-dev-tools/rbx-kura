# Getting started

This page builds a small game, one step at a time. Players earn coins, buy a sword with them, buy more coins with Robux, and give coins to each other. Each step adds a few lines to one server script, and each step works on its own: you can stop after any of them.

Every script on this page is run by the tests of the library at every change, so what you copy works.

!!! warning "Before 1.0"
    No game with real players runs on the library yet. Start with a game in development. The [status table](https://github.com/rbx-dev-tools/rbx-playerdata#status) says what is ready.

## 1. Install

The library is not on Wally or pesde yet. Add the repository as a git submodule:

```sh
git submodule add https://github.com/rbx-dev-tools/rbx-playerdata vendor/rbx-playerdata
```

Then, in your Rojo project file, put its `src` folder in ServerStorage under the name `PlayerData`:

```json
{
  "ServerStorage": {
    "PlayerData": { "$path": "vendor/rbx-playerdata/src" }
  }
}
```

The library runs on the server only. A client never writes its own data.

## 2. Your first saved value

Create a Script in ServerScriptService and paste this into it:

<!-- example: tutorial/firstScript -->
```luau
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local PlayerData = require(ServerStorage.PlayerData)

local services =
    PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })

local coins = playerData.slice({ key = "coins", default = { balance = 0 } })

local earn = coins.operation({
    name = "Coins.earn",
    run = function(data, amount: number)
        return { balance = data.balance + amount }, nil
    end,
})

PlayerData.bindPlayers(playerData, services, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

coins.observe(function(userId, data)
    local player = Players:GetPlayerByUserId(userId)
    if player == nil then
        return
    end
    local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
    leaderstats.Name = "leaderstats"
    leaderstats.Parent = player
    local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
    shown.Name = "Coins"
    shown.Value = data.balance
    shown.Parent = leaderstats
end)

while true do
    task.wait(60)
    for _, player in Players:GetPlayers() do
        playerData.apply(player.UserId, earn, 10)
    end
end
```

Press Play and wait a minute: the leaderboard shows 10 coins, then 20. Stop, press Play again: the coins are still there.

!!! note "In Studio"
    Data stores need a published place with *Enable Studio Access to API Services* turned on (Game Settings, Security). Without it, the library keeps the data in memory for the session and says so once in the output. Your test data lives apart from the data of the live game, so a test never touches a real player.

### What just happened

- **`createRobloxServices`** hands the library the Roblox globals it needs. The library never reads a global itself, so the same code can also run in tests outside Roblox.
- **`createPlayerData`** creates the library for your game. `game` is a short name for your game, used in the names of its data stores. `dataVersion` starts at 1.
- **A slice** is one part of a player's data, owned by one feature: here the coins. It has a key and a default. A new player starts with the default, `{ balance = 0 }`.
- **An operation** is a named change of a slice. Its `run` function gets the current data and returns the new data. It must not wait, and it must not read anything but its arguments: the library may run it twice to check it. `playerData.apply(userId, earn, 10)` runs it on one player. It never waits either: the change is made in memory, and the library saves it a few seconds later.
- **`bindPlayers`** loads the data of each player who joins and saves it when they leave. While a server holds a player's data, it has a **session** for that player: no other server can change that data. If the data cannot be loaded, or another server takes it over, the player is sent away with the message you gave.
- **`coins.observe`** calls your function with the coins of each player as soon as they are loaded, then again after every change. That is where the leaderboard is updated.
- **When the server shuts down**, the library saves every player. There is nothing to write.

## 3. An inventory and a shop

Now coins can be spent. First, tell the library that coins are worth something. Add these lines right after the line that creates `coins`:

<!-- example: tutorial/shop.total -->
```luau
coins.total("coins", function(data)
    return data.balance
end)
```

This declares a **total**: a number the library measures before and after every change. When a total goes down, value leaves the player, and that must happen through an operation, which the library can check and count.

Next, the inventory and two operations. Add them after `earn`, before `bindPlayers`. Every slice and every operation must exist before the first player is loaded.

<!-- example: tutorial/shop.shop -->
```luau
type Inventory = { items: { [string]: boolean } }
local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

local spend = coins.operation({
    name = "Coins.spend",
    run = function(data, price: number): ({ balance: number }?, string?)
        if data.balance < price then
            return nil, "NotEnough"
        end
        return { balance = data.balance - price }, nil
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

An operation can say no: it returns `nil` instead of new data, and a second value that says why. Such an operation states what it returns, as in `: ({ balance: number }?, string?)`. `Inventory` names the type of the inventory, so the default `{ items = {} }` is not read as an empty table.

A field of a type that may be absent (`lastDaily: number?`) is left out of the default, and the slice lists it in `optional = { "lastDaily" }` (a field of a nested record is a path, `"pet.nickname"`) so that `unknownFields = "refuse"` does not turn away a record that holds it. A name the default already holds is an error at declaration.

The `run` of `addItem` changes `data` in place and returns it. That is allowed: `run` gets a copy of the data, never the saved value.

Last, the shop itself. Put a Part named `Shop` in Workspace with a ProximityPrompt inside, and a RemoteEvent named `ShopMessage` in ReplicatedStorage (a LocalScript of yours shows its text). Add `local ReplicatedStorage = game:GetService("ReplicatedStorage")` at the top of the script, and these lines after the leaderboard code:

<!-- example: tutorial/shop.buy -->
```luau
local SWORD_PRICE = 100
local ShopMessage = ReplicatedStorage.ShopMessage

workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
    local result = playerData.applyAll({
        playerData.step(player.UserId, spend, SWORD_PRICE),
        playerData.step(player.UserId, addItem, "Sword"),
    })
    if result.ok then
        ShopMessage:FireClient(player, "You bought a sword!")
    end
end)
```

`applyAll` runs several operations together: the coins go down and the sword comes in, or nothing changes at all. A player who cannot pay gets no sword, and a player who already has one keeps their coins.

??? example "The whole script after this step"
    <!-- example: tutorial/shop -->
    ```luau
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    type Inventory = { items: { [string]: boolean } }
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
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

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    coins.observe(function(userId, data)
        local player = Players:GetPlayerByUserId(userId)
        if player == nil then
            return
        end
        local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player
        local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Value = data.balance
        shown.Parent = leaderstats
    end)

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = playerData.applyAll({
            playerData.step(player.UserId, spend, SWORD_PRICE),
            playerData.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        end
    end)

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    ```

## 4. Sell coins for Robux

Create a developer product in the Creator Hub and note its id. The library handles the purchase with a module, **receipts**. Create it right after `createPlayerData`, before any player is loaded:

<!-- example: tutorial/robux.receipts -->
```luau
local receipts = PlayerData.createReceipts(playerData)
```

Then tell it which operation a product runs, and with what. Put this with the other declarations, before `bindPlayers`. A purchase of this product runs `earn` with 500:

<!-- example: tutorial/robux.product -->
```luau
local COINS_PRODUCT = 1234567890 -- the id of your developer product
receipts.handle(COINS_PRODUCT, earn, function()
    return 500
end)
```

Finally, give Roblox the function that processes purchases. Add `local MarketplaceService = game:GetService("MarketplaceService")` at the top, and this after `bindPlayers`:

<!-- example: tutorial/robux.process -->
```luau
MarketplaceService.ProcessReceipt = function(receiptInfo)
    return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
end
```

A purchase is never lost and never granted twice. The coins and the id of the purchase are saved together, and Roblox is told the purchase went through only once that save has landed. If anything fails before that, Roblox asks again later, on this server or another, and the library knows from the saved id whether it was already granted.

??? example "The whole script after this step"
    <!-- example: tutorial/robux -->
    ```luau
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    local receipts = PlayerData.createReceipts(playerData)

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    type Inventory = { items: { [string]: boolean } }
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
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

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end

    coins.observe(function(userId, data)
        local player = Players:GetPlayerByUserId(userId)
        if player == nil then
            return
        end
        local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player
        local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Value = data.balance
        shown.Parent = leaderstats
    end)

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = playerData.applyAll({
            playerData.step(player.UserId, spend, SWORD_PRICE),
            playerData.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        end
    end)

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    ```

## 5. Gift coins to another player

A gift takes coins from one player and gives them to another, who may be on this server, on another server, or offline. Another module does it, the **inbox**. Create it next to `receipts`:

<!-- example: tutorial/gifts.inbox -->
```luau
local inbox = PlayerData.createInbox(playerData)
```

A gift is two operations: one takes the coins from the sender, the other gives them to the receiver. Both get the same arguments. Add them with the other declarations, before `bindPlayers`:

<!-- example: tutorial/gifts.transfer -->
```luau
local give = coins.operation({
    name = "Coins.give",
    run = function(data, gift: { amount: number }): ({ balance: number }?, string?)
        if gift.amount <= 0 or gift.amount % 1 ~= 0 or data.balance < gift.amount then
            return nil, "NotEnough"
        end
        return { balance = data.balance - gift.amount }, nil
    end,
})

local receive = coins.operation({
    name = "Coins.receive",
    run = function(data, gift: { amount: number })
        return { balance = data.balance + gift.amount }, nil
    end,
})

local giftCoins = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })
```

The client asks for a gift through a RemoteEvent named `GiftCoins` in ReplicatedStorage. Anything a client sends can be wrong or made up, so check its type first. `give` refuses an amount the sender does not have.

<!-- example: tutorial/gifts.send -->
```luau
ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId, amount)
    if type(toUserId) ~= "number" or type(amount) ~= "number" then
        return
    end
    inbox.send(player.UserId, toUserId, giftCoins, { amount = amount })
end)
```

The coins leave the sender at once. They reach the receiver exactly once: right away if the receiver is on this server, or when their data is next loaded, wherever that is.

??? example "The whole script after this step"
    <!-- example: tutorial/gifts -->
    ```luau
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    local receipts = PlayerData.createReceipts(playerData)
    local inbox = PlayerData.createInbox(playerData)

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    type Inventory = { items: { [string]: boolean } }
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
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

    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, string?)
            if gift.amount <= 0 or gift.amount % 1 ~= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - gift.amount }, nil
        end,
    })

    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })

    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end

    coins.observe(function(userId, data)
        local player = Players:GetPlayerByUserId(userId)
        if player == nil then
            return
        end
        local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player
        local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Value = data.balance
        shown.Parent = leaderstats
    end)

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = playerData.applyAll({
            playerData.step(player.UserId, spend, SWORD_PRICE),
            playerData.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        end
    end)

    ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId, amount)
        if type(toUserId) ~= "number" or type(amount) ~= "number" then
            return
        end
        inbox.send(player.UserId, toUserId, giftCoins, { amount = amount })
    end)

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    ```

## 6. When the shop says no

Every call that can fail answers a result: `{ ok = true, ... }`, or `{ ok = false, reason = ... }`. A shop meets three reasons:

- **`Refused`**: an operation said no. `result.step` tells which one: here, not enough coins, or a sword already owned.
- **`NotConfirmed`**: for a moment, this server cannot be sure it still holds the player's data (a save did not land yet, or the player is changing server). Nothing of value may move then. Ask the player to try again.
- **`NotLoaded`**: the player's data is not loaded yet, or is gone.

Replace the shop handler of step 3 with this one:

<!-- example: tutorial/refusals.buy -->
```luau
workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
    local result = playerData.applyAll({
        playerData.step(player.UserId, spend, SWORD_PRICE),
        playerData.step(player.UserId, addItem, "Sword"),
    })
    if result.ok then
        ShopMessage:FireClient(player, "You bought a sword!")
    elseif result.reason == "Refused" and result.step and result.step.operation == "Coins.spend" then
        ShopMessage:FireClient(player, `You need {SWORD_PRICE} coins.`)
    elseif result.reason == "Refused" then
        ShopMessage:FireClient(player, "You have a sword already.")
    elseif result.reason == "NotConfirmed" then
        ShopMessage:FireClient(player, "The shop is closed for a moment. Try again.")
    else
        ShopMessage:FireClient(player, "You cannot buy right now.")
    end
end)
```

Every reason is listed with what to do in [Reasons](reference/reasons.md).

??? example "The whole script after this step"
    <!-- example: tutorial/refusals -->
    ```luau
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    local receipts = PlayerData.createReceipts(playerData)
    local inbox = PlayerData.createInbox(playerData)

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    type Inventory = { items: { [string]: boolean } }
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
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

    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, string?)
            if gift.amount <= 0 or gift.amount % 1 ~= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - gift.amount }, nil
        end,
    })

    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })

    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end

    coins.observe(function(userId, data)
        local player = Players:GetPlayerByUserId(userId)
        if player == nil then
            return
        end
        local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player
        local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Value = data.balance
        shown.Parent = leaderstats
    end)

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = playerData.applyAll({
            playerData.step(player.UserId, spend, SWORD_PRICE),
            playerData.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        elseif result.reason == "Refused" and result.step and result.step.operation == "Coins.spend" then
            ShopMessage:FireClient(player, `You need {SWORD_PRICE} coins.`)
        elseif result.reason == "Refused" then
            ShopMessage:FireClient(player, "You have a sword already.")
        elseif result.reason == "NotConfirmed" then
            ShopMessage:FireClient(player, "The shop is closed for a moment. Try again.")
        else
            ShopMessage:FireClient(player, "You cannot buy right now.")
        end
    end)

    ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId, amount)
        if type(toUserId) ~= "number" or type(amount) ~= "number" then
            return
        end
        inbox.send(player.UserId, toUserId, giftCoins, { amount = amount })
    end)

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    ```

## 7. A setting

Not everything is value. A setting, such as music on or off, is changed with a plain `update` instead of an operation. Add the slice with the others, before `bindPlayers`:

<!-- example: tutorial/settings.slice -->
```luau
local settings = playerData.slice({ key = "settings", default = { music = true } })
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
    return playerData.read(player.UserId, settings)
end
```

`update` works like an operation with no name: it gets a copy of the data and returns the new data. `read` answers the data of a player, or `nil` when it is not loaded. Neither waits. The data `read` gives you is frozen: change a copy through `update`, never the table itself.

`update` must not lower a total: in Studio it raises. To take coins away, write an operation, as `spend` does.

??? example "The whole script after this step"
    <!-- example: tutorial/settings -->
    ```luau
    local MarketplaceService = game:GetService("MarketplaceService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local ServerStorage = game:GetService("ServerStorage")
    local PlayerData = require(ServerStorage.PlayerData)

    local services =
        PlayerData.createRobloxServices({ game = game, task = task, Instance = Instance, Enum = Enum, warn = warn })
    local playerData = PlayerData.createPlayerData(services, { game = "mygame", dataVersion = 1 })
    local receipts = PlayerData.createReceipts(playerData)
    local inbox = PlayerData.createInbox(playerData)

    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    type Inventory = { items: { [string]: boolean } }
    local inventory = playerData.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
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

    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, string?)
            if gift.amount <= 0 or gift.amount % 1 ~= 0 or data.balance < gift.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - gift.amount }, nil
        end,
    })

    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })

    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })

    local settings = playerData.slice({ key = "settings", default = { music = true } })

    PlayerData.bindPlayers(playerData, services, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
    end

    coins.observe(function(userId, data)
        local player = Players:GetPlayerByUserId(userId)
        if player == nil then
            return
        end
        local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
        leaderstats.Name = "leaderstats"
        leaderstats.Parent = player
        local shown = leaderstats:FindFirstChild("Coins") or Instance.new("IntValue")
        shown.Name = "Coins"
        shown.Value = data.balance
        shown.Parent = leaderstats
    end)

    local SWORD_PRICE = 100
    local ShopMessage = ReplicatedStorage.ShopMessage

    workspace.Shop.ProximityPrompt.Triggered:Connect(function(player)
        local result = playerData.applyAll({
            playerData.step(player.UserId, spend, SWORD_PRICE),
            playerData.step(player.UserId, addItem, "Sword"),
        })
        if result.ok then
            ShopMessage:FireClient(player, "You bought a sword!")
        elseif result.reason == "Refused" and result.step and result.step.operation == "Coins.spend" then
            ShopMessage:FireClient(player, `You need {SWORD_PRICE} coins.`)
        elseif result.reason == "Refused" then
            ShopMessage:FireClient(player, "You have a sword already.")
        elseif result.reason == "NotConfirmed" then
            ShopMessage:FireClient(player, "The shop is closed for a moment. Try again.")
        else
            ShopMessage:FireClient(player, "You cannot buy right now.")
        end
    end)

    ReplicatedStorage.GiftCoins.OnServerEvent:Connect(function(player, toUserId, amount)
        if type(toUserId) ~= "number" or type(amount) ~= "number" then
            return
        end
        inbox.send(player.UserId, toUserId, giftCoins, { amount = amount })
    end)

    ReplicatedStorage.ToggleMusic.OnServerEvent:Connect(function(player)
        settings.update(player.UserId, function(data)
            data.music = not data.music
            return data
        end)
    end)

    ReplicatedStorage.GetSettings.OnServerInvoke = function(player)
        return playerData.read(player.UserId, settings)
    end

    while true do
        task.wait(60)
        for _, player in Players:GetPlayers() do
            playerData.apply(player.UserId, earn, 10)
        end
    end
    ```

## Before you release

Set up Roblox's native alerts first ([documentation](https://create.roblox.com/docs/production/analytics/alerts)): in the Creator Hub, **Configure > Alerts**, with a webhook, on the data store metrics (requests, errors, storage). They need no code, and they see what the game cannot report itself: a server that crashed, a data store that fails everywhere at once.

## Next

- [The example game](guides/example-game.md): the same game as a module your own tests can run.
- [Studio and testing](guides/studio-and-testing.md): what Studio checks for you, and tests in Lune with failures on demand.
- [Recipes](guides/recipes.md): daily rewards, leaderboards, teleports and more, each in a few lines.
- [Named operations](concepts/operations.md), [When value can move](concepts/moving-value.md) and [Sessions and the lease](concepts/sessions.md): how it works.
- [API](reference/api.md), [Options](reference/options.md) and [Reasons](reference/reasons.md): everything, listed.
