-- Transactions page: a player and the chest of a world, in two stores of one server, moved by one
-- trade (design 36).
local Kura = require("../../../../src")
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Items = { items: { [string]: boolean } }

return function(players: Kura.Store, worlds: Kura.Store)
    --- page
    -- One module over both stores, created before any record is loaded.
    local transactions = Transactions.create(players, { instances = { worlds } })

    local bag = players.slice<<Items>>({ key = "bag", default = { items = {} } })
    local chest = worlds.slice<<Items>>({ key = "chest", default = { items = {} } })
    local give = bag.operation({
        name = "Bag.give",
        run = function(data, item: string): (Items?, string?)
            if not data.items[item] then
                return nil, "NotThere"
            end
            data.items[item] = nil
            return data, nil
        end,
    })
    local stash = chest.operation({
        name = "Chest.stash",
        run = function(data, item: string): (Items?, string?)
            data.items[item] = true
            return data, nil
        end,
    })

    -- Never yields. The player loses the item and the chest gets it, or neither.
    local function putInChest(userId: number, worldId: string, item: string): Kura.Pending<nil>
        return transactions.transact({
            transactions.step(userId, give, item),
            transactions.step(worldId, stash, item),
        })
    end
    --- end

    return { bag = bag, chest = chest, putInChest = putInChest, transactions = transactions }
end
