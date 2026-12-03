-- Transactions page: what a trade costs, and the patterns that keep a game within the write
-- budget: many items in one trade, and a chest session committed as one trade.
local Kura = require("../../../../src")
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Items = { items: { [string]: boolean } }

local function takeOut(data: Items, item: string): (Items?, string?)
    if not data.items[item] then
        return nil, "NotThere"
    end
    data.items[item] = nil
    return data, nil
end

local function putIn(data: Items, item: string): (Items?, string?)
    data.items[item] = true
    return data, nil
end

return function(players: Kura.Store, worlds: Kura.Store)
    local transactions = Transactions.create(players, { instances = { worlds } })
    local bag = players.slice<<Items>>({ key = "bag", default = { items = {} } })
    local chest = worlds.slice<<Items>>({ key = "chest", default = { items = {} } })
    local give = bag.operation({ name = "Bag.give", run = takeOut })
    local receive = bag.operation({ name = "Bag.receive", run = putIn })
    local stash = chest.operation({ name = "Chest.stash", run = putIn })
    local pick = chest.operation({ name = "Chest.pick", run = takeOut })

    --- page
    --- piece manyItems
    -- Forty items cost the writes of one: one step per item, one trade.
    local function putAllInChest(userId: number, worldId: string, items: { string }): Kura.Pending<nil>
        local steps: { Kura.OperationStep } = {}
        for _, item in items do
            table.insert(steps, transactions.step(userId, give, item))
            table.insert(steps, transactions.step(worldId, stash, item))
        end
        return transactions.transact(steps)
    end
    --- end piece

    --- piece chestSession
    -- The moves of an open chest pile up, and go as ONE trade when the chest closes and every few
    -- seconds from the game's loop. A move undone before the commit costs nothing.
    local function openChest(userId: number, worldId: string)
        local moves: { [string]: "take" | "put" } = {}
        local session = {}
        function session.take(item: string)
            if moves[item] == "put" then
                moves[item] = nil
            else
                moves[item] = "take"
            end
        end
        function session.put(item: string)
            if moves[item] == "take" then
                moves[item] = nil
            else
                moves[item] = "put"
            end
        end
        -- Nil when there is nothing to commit. A refused commit applies none of its moves.
        function session.commit(): Kura.Pending<nil>?
            local steps: { Kura.OperationStep } = {}
            for item, move in moves do
                if move == "take" then
                    table.insert(steps, transactions.step(worldId, pick, item))
                    table.insert(steps, transactions.step(userId, receive, item))
                else
                    table.insert(steps, transactions.step(userId, give, item))
                    table.insert(steps, transactions.step(worldId, stash, item))
                end
            end
            table.clear(moves)
            return if #steps > 0 then transactions.transact(steps) else nil
        end
        return session
    end
    --- end piece
    --- end

    return { bag = bag, chest = chest, putAllInChest = putAllInChest, openChest = openChest }
end
