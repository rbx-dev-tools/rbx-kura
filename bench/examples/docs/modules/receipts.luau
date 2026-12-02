-- Receipts page: a ModuleScript that declares everything a shop of developer products needs.

--- page
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Receipts = require("../../../../modules/receipts") -- shown: local Receipts = require(game:GetService("ServerStorage").Packages.Receipts)

type Gems = { amount: number }

-- The ids of your developer products (made-up ids here).
local GEMS_100, GEMS_550, STARTER_PACK = 1234567890, 1234567891, 1234567892

return function(store: Kura.Store)
    local receipts = Receipts.create(store) -- before any player is loaded
    local gems = store.slice<<Gems>>({
        key = "gems",
        default = { amount = 0 },
        valuables = {
            gems = function(data)
                return data.amount
            end,
        },
    })
    local grantGems = gems.operation({
        name = "Gems.purchase",
        category = "IAP",
        run = function(data, bought: number)
            return { amount = data.amount + bought }, data.amount + bought
        end,
    })

    -- A product is bound to an operation on the buyer. The third argument builds the arguments of
    -- that operation from the receipt.
    receipts.handle(GEMS_100, grantGems, function(_receipt)
        return 100
    end)
    receipts.handle(GEMS_550, grantGems, function(_receipt)
        return 550
    end)

    -- A product that changes two slices: one `applyAll`, so one change of memory. A grant never
    -- refuses for good: this one gives the gems again to a player who owns the perk already.
    local perks = store.slice({ key = "perks", default = { starter = false } })
    local unlock = perks.action({
        name = "Perks.starter",
        run = function(_data)
            return { starter = true }, nil
        end,
    })
    receipts.handleWith(STARTER_PACK, function(receipt)
        return store.applyAll({
            store.step(receipt.PlayerId, unlock),
            store.step(receipt.PlayerId, grantGems, 200),
        }).ok
    end)

    return { receipts = receipts, gems = gems, perks = perks }
end
