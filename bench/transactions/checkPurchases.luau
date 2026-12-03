-- The purchases of a product that acts on a world, over the stored records of players and worlds at
-- rest (`worldPurchase`). A purchase is in a voucher of its buyer's record until a trade moves it
-- into its world, where `times` counts its applications. So, from the keys alone:
--
--   E2  a purchase was applied to a world twice, or applied while its voucher is still held (it
--       could be spent again), or held twice
--   T5  a purchase Roblox was told is granted is in no voucher and in no world (lost)
--   T5  a purchase is still not granted once every buyer came back (Roblox would ask for ever),
--       or still a voucher once buyers and worlds were all held together (never applied)
--   T2  a redemption reported done did not apply its purchases, one reported failed did, or one
--       applied some of its purchases only
--
-- Adds the counts of the run to `counters`.
local ShopTypes = require("./ShopTypes")
local TradeTypes = require("./TradeTypes")
local shaped = require("../transfers/shaped")

local VOUCHERS: ShopTypes.Vouchers = { aim = "", held = {} }
local BOOSTS: ShopTypes.Boosts = { level = 0, times = {}, by = {} }

local function checkPurchases(
    stored: { TradeTypes.Stored },
    shop: ShopTypes.Shop,
    violations: { TradeTypes.Violation },
    counters: { [string]: number }
)
    local function breach(id: string, rule: string, detail: string)
        table.insert(violations, { id = id, rule = rule, detail = detail })
    end
    local held: { [string]: number } = {}
    local applied: { [string]: number } = {}
    local lastBy: { [string]: string } = {}
    for _, one in stored do
        local vouchers = one.record.data.vouchers
        if vouchers ~= nil then
            for purchaseId in shaped(VOUCHERS, vouchers).held do
                held[purchaseId] = (held[purchaseId] or 0) + 1
            end
        end
        local boosts = one.record.data.boosts
        if boosts ~= nil then
            local world = shaped(BOOSTS, boosts)
            for purchaseId, times in world.times do
                applied[purchaseId] = (applied[purchaseId] or 0) + times
            end
            for purchaseId, by in world.by do
                lastBy[purchaseId] = by
            end
        end
    end

    local granted, presented, worlds = 0, 0, 0
    for _, purchase in shop.purchases do
        local id = purchase.receipt.PurchaseId
        local inVoucher, inWorld = held[id] or 0, applied[id] or 0
        local where = `{id} of {purchase.receipt.PlayerId}: voucher {inVoucher}, applied {inWorld}, `
            .. `granted {purchase.granted}, presented {purchase.presented}`
        presented += purchase.presented
        if purchase.granted then
            granted += 1
        end
        worlds += inWorld
        if inWorld > 1 or inVoucher > 1 or (inWorld > 0 and inVoucher > 0) then
            breach("E2", "a purchase acts on a world twice", where)
        elseif purchase.granted and inWorld == 0 and inVoucher == 0 then
            breach("T5", "a purchase Roblox was told is granted is lost", where)
        elseif not purchase.granted then
            breach("T5", "a purchase is still not granted once every buyer came back", where)
        elseif inVoucher > 0 then
            breach("T5", "a granted purchase never reached its world", where)
        end
    end

    local done, failed = 0, 0
    for _, redemption in shop.redemptions do
        local status = redemption.pending.status()
        -- Whether the world holds each purchase as applied by this redemption.
        local all, any = true, false
        for _, purchaseId in redemption.purchases do
            local mine = lastBy[purchaseId] == redemption.id
            all, any = all and mine, any or mine
        end
        local where = `{redemption.id} of {table.concat(redemption.purchases, ", ")} on {redemption.world}`
        if any and not all then
            breach("T2", "a redemption is applied to some of its purchases only", where)
        end
        if status == "done" then
            done += 1
            if not all then
                breach("T2", "a redemption reported done is not in the world", where)
            end
        elseif status == "failed" then
            failed += 1
            local answer = redemption.pending.result()
            if answer ~= nil and not answer.ok then
                local name = "shop.refused." .. answer.reason
                counters[name] = (counters[name] or 0) + 1
            end
            if any then
                breach("T2", "a redemption reported failed is in the world", where)
            end
        end
    end

    counters["shop.purchases"] = #shop.purchases
    counters["shop.granted"] = granted
    counters["shop.presented"] = presented
    counters["shop.applied"] = worlds
    counters["shop.redemptions"] = #shop.redemptions
    counters["shop.redeemed"] = done
    counters["shop.redeemFailed"] = failed
end

return checkPurchases
