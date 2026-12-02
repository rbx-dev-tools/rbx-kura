-- A trade and a dropped item written the way a developer writes them against the public API, with
-- no annotation on anything the library hands out (requirement A16). The marks are read by
-- `lune run completion`, as in `shopFeature.luau`; the expectations are in `completionCases.luau`.
-- Analysed, never run; stylua leaves this folder alone.
local Kura = require("../../../src")
local Drops = require("../../../modules/drops")
local Inbox = require("../../../modules/inbox")
local Transactions = require("../../../modules/transactions")

type Coins = { balance: number }
type Bag = { swords: { [string]: { dropped: boolean } } }

return function(services: Kura.Services, sellerId: number, buyerId: number)
    local store = Kura.createStore({ services = services, storeName = "mygame" })
    local transactions = Transactions.create(store)
    local inbox = Inbox.create(store)
    local drops = Drops.create(store, inbox)

    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local bag = store.slice<<Bag>>({ key = "bag", default = { swords = {} } })
    local pay = coins.operation({
        name = "Coins.pay",
        run = function(data, price: number): (Coins?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
        end,
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, price: number)
            return { balance = data.balance + price }, nil
        end,
    })
    local function mark(name: string, dropped: boolean)
        return bag.operation({
            name = name,
            run = function(data, item: { id: string }): (Bag?, string?)
                local sword = data.swords[item.id]
                if sword == nil then
                    return nil, "NotThere"
                end
                sword.dropped = dropped
                return data, nil
            end,
        })
    end
    local take = bag.operation({
        name = "Bag.take",
        run = function(data, item: { id: string })
            data.swords[item.id] = nil
            return data, nil
        end,
    })
    local add = bag.operation({
        name = "Bag.add",
        run = function(data, item: { id: string })
            data.swords[item.id] = { dropped = false }
            return data, nil
        end,
    })

    -- A trade: each step is checked against its operation.
    local trade = transactions.--[[@transactions]]transact({
        transactions.step(buyerId, pay, 50),
        transactions.step(sellerId, earn, --[[@step.wrong="fifty"),]]50),
    })
    trade.settled(function(result)
        local _done = result.--[[@trade.result]]ok
    end)

    -- A dropped item: `drop` is given what the operations of its kind take.
    local sword = drops.kind({
        name = "Bag.sword",
        drop = mark("Bag.drop", true),
        restore = mark("Bag.restore", false),
        transfer = inbox.transfer({ name = "Bag.pickUp", debit = take, credit = add }),
    })
    local _dropped = drops.--[[@drops]]drop(sellerId, sword, "sword-1", --[[@drop.wrong=42)]]{ id = "sword-1" })
end
