-- Slices and operations page, Several slices at once: `applyAll` keeps every step or none, and
-- says which step refused.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, player: DocsTypes.Player)
    local coins = store.slice({ key = "coins", default = { balance = 150 } })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): ({ balance: number }?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            data.balance -= price
            return data, nil
        end,
    })
    --- page
    type Inventory = { items: { [string]: boolean } }
    local inventory = store.slice<<Inventory>>({ key = "inventory", default = { items = {} } })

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

    --- end
    store.loadAsync(player.UserId)
    --- page
    -- The coins go down and the sword comes in, or nothing changes at all.
    local bought = store.applyAll({
        store.step(player.UserId, spend, 100),
        store.step(player.UserId, addItem, "Sword"),
    })
    -- bought = { ok = true, value = {}, data = { { balance = 50 }, { items = { Sword = true } } } }

    local again = store.applyAll({
        store.step(player.UserId, spend, 100),
        store.step(player.UserId, addItem, "Sword"),
    })
    -- again = { ok = false, reason = "Refused", detail = "NotEnough",
    --     step = { index = 1, operation = "Coins.spend", slice = "coins",
    --         cause = { kind = "refused", result = "NotEnough" } } }
    --- end
    return bought, again
end
