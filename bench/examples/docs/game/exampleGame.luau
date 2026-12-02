-- The example game page: a complete small game on Kura, coins, an inventory of unique
-- items, a shop, a developer product and a gift, as a ModuleScript whose engine is given to it, so
-- that the game's own specs can run it. Its spec runs it on the memory world, and
-- `lune run completion` analyses it under both type solvers.

--- page
local Inbox = require("../../../../modules/inbox") -- shown: local Inbox = require(game:GetService("ServerStorage").Packages.Inbox)
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Receipts = require("../../../../modules/receipts") -- shown: local Receipts = require(game:GetService("ServerStorage").Packages.Receipts)

export type Coins = { balance: number }
export type Item = { kind: string, level: number }
export type Inventory = { items: { [string]: Item } }

local SWORD_PRICE = 100
-- The id of the developer product "500 coins" (a made-up id).
local COINS_PRODUCT = 1234567890
local COINS_PER_PURCHASE = 500

-- `services`: nil on Roblox, where the library finds the engine; a memory world's in a spec.
local function createExampleGame(services: Kura.Services?)
    local store = Kura.createStore({
        services = services,
        storeName = "example", -- a new name starts every player from empty data, before release
    })
    -- The modules this game uses, created before any player is loaded.
    local receipts = Receipts.create(store)
    local inbox = Inbox.create(store)

    -- Coins: a slice is a key and a default, and `<<Coins>>` gives it a named type. The balance is
    -- value, so it is one of its valuables: the library then knows when coins leave a record.
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        studio = { balance = 10000 }, -- what a new profile starts with in Studio
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })

    -- The inventory: each item has an id of its own, a valuable that gives a set of ids, so an item
    -- can never be in two records at once.
    local inventory = store.slice<<Inventory>>({
        key = "inventory",
        default = { items = {} },
        valuables = {
            items = function(data)
                local held: { [string]: boolean } = {}
                for id in data.items do
                    held[id] = true
                end
                return held
            end,
        },
    })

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
    local function buySword(userId: number, itemId: string): Kura.Result<{ unknown }>
        return store.applyAll({
            store.step(userId, spend, SWORD_PRICE),
            store.step(userId, addItem, { id = itemId, kind = "sword" }),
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
    local function sendGift(fromUserId: number, toUserId: number, amount: number): Kura.Pending<nil>
        return inbox.send(fromUserId, toUserId, giftCoins, { amount = amount })
    end

    -- What the interface shows: read never yields, and nil means the player is not loaded.
    local function balanceOf(userId: number): number?
        local held = store.read(userId, coins)
        return if held ~= nil then held.balance else nil
    end

    -- What to tell a player whose purchase in the shop did not go through.
    local function explain(reason: Kura.Reason): string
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
        store = store,
        coins = coins,
        inventory = inventory,
        earn = earn,
        buySword = buySword,
        sendGift = sendGift,
        balanceOf = balanceOf,
        explain = explain,
        processReceipt = receipts.processAsync,
        -- Loads each player who arrives and releases each player who leaves.
        start = function(): Kura.Cleanup
            return Kura.bindPlayersAsync(store, {
                loadFailed = "Your data could not be loaded. Please rejoin.",
                sessionLost = "You joined another server.",
            })
        end,
    }
end

return createExampleGame
