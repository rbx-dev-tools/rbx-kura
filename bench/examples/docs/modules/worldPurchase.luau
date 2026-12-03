-- Receipts page: a developer product that acts on a world of another store. The receipt only
-- credits a voucher in the buyer's record; a trade across the two stores spends it on the world.
local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts") -- shown: local Receipts = require(game:GetService("ServerStorage").Packages.Receipts)
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

return function(players: Kura.Store, worlds: Kura.Store)
    --- page
    --- piece grant
    -- The world each voucher is for, by purchase id, and the world the next purchase is for.
    type Vouchers = { aim: string, held: { [string]: string } }
    type Boosts = { level: number }
    local WORLD_BOOST = 1234567890 -- the id of your developer product

    -- Both before any record is loaded.
    local receipts = Receipts.create(players)
    local transactions = Transactions.create(players, { instances = { worlds } })

    local vouchers = players.slice<<Vouchers>>({ key = "vouchers", default = { aim = "", held = {} } })
    local boosts = worlds.slice<<Boosts>>({ key = "boosts", default = { level = 0 } })

    -- The grant: one voucher in the buyer's record, and nothing else. The receipt is as safe as
    -- any other: the voucher and the purchase id leave in one write.
    local credit = vouchers.operation({
        name = "Vouchers.credit",
        run = function(data, purchaseId: string)
            data.held[purchaseId] = data.aim
            return data, nil
        end,
    })
    receipts.handle(WORLD_BOOST, credit, function(receipt)
        return receipt.PurchaseId
    end)
    --- end piece

    --- piece redeem
    -- Spending a voucher on its world: one trade, both records or neither.
    local spend = vouchers.operation({
        name = "Vouchers.spend",
        run = function(data, purchaseId: string): (Vouchers?, string?)
            if data.held[purchaseId] == nil then
                return nil, "NoVoucher"
            end
            data.held[purchaseId] = nil
            return data, nil
        end,
    })
    local boost = boosts.operation({
        name = "Boosts.add",
        run = function(data, _purchaseId: string)
            data.level += 1
            return data, nil
        end,
    })

    -- Run when the buyer and the world are both held here (the buyer joins, the world loads, a
    -- purchase is granted), and again when a trade settles `failed`. Never yields. Every voucher
    -- for the world in ONE trade: a record takes one trade at a time (`Busy`), and forty steps
    -- cost the writes of one. Nil when there is nothing to spend here: the vouchers wait.
    local function redeem(userId: number, worldId: string): Kura.Pending<nil>?
        local data = players.read(userId, vouchers)
        if data == nil or worlds.read(worldId, boosts) == nil then
            return nil
        end
        local steps: { Kura.OperationStep } = {}
        for purchaseId, target in data.held do
            if target == worldId then
                table.insert(steps, transactions.step(userId, spend, purchaseId))
                table.insert(steps, transactions.step(worldId, boost, purchaseId))
            end
        end
        return if #steps > 0 then transactions.transact(steps) else nil
    end
    --- end piece

    --- piece aim
    -- Before the prompt opens: the world the purchase is for, in the buyer's record, saved. Prompt
    -- only when it answers "Saved": a receipt names no world, so the grant reads it from there.
    local aim = vouchers.operation({
        name = "Vouchers.aim",
        run = function(data, worldId: string)
            data.aim = worldId
            return data, nil
        end,
    })
    local function aimAsync(userId: number, worldId: string): Kura.SaveOutcome
        if not players.apply(userId, aim, worldId).ok then
            return "NotOwned"
        end
        return players.saveAsync(userId)
    end
    --- end piece
    --- end

    return {
        receipts = receipts,
        transactions = transactions,
        vouchers = vouchers,
        boosts = boosts,
        aimAsync = aimAsync,
        redeem = redeem,
    }
end
