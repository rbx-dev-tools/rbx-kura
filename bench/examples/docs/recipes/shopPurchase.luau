-- Recipes page: a shop that takes coins and gives an item, all or nothing.
local PlayerData = require("../../../../src")

--- page
local PRICES: { [string]: number } = { sword = 100, shield = 80 }

return function(playerData: PlayerData.PlayerData, spend: PlayerData.Operation<number, number>)
    local bag = playerData.slice({ key = "bag", default = { items = {} :: { [string]: string } } })
    local add = bag.operation({
        name = "Bag.add",
        category = "Shop",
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
        local bought = playerData.applyAll({
            playerData.step(userId, spend, price),
            playerData.step(userId, add, { id = itemId, kind = kind }),
        })
        local refused = if not bought.ok and bought.reason == "Refused" then "You cannot buy this." else "Try again."
        return if bought.ok then "Bought." else refused
    end
end
