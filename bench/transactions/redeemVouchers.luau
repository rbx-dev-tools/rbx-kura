-- What a game runs when a buyer and a world are both held by its server: the vouchers of the buyer
-- whose world is here are spent by one trade per world across the players' and the worlds'
-- instances, the vouchers out of the buyer's record and the boosts into the world's, all or none.
-- One trade for all of them: a record takes one trade at a time, and forty steps cost the writes
-- of one. A voucher whose world is elsewhere waits. Never yields. Returns the trades it started.
local KuraTypes = require("../../src/KuraTypes")
local ShopTypes = require("./ShopTypes")
local TradeTypes = require("./TradeTypes")
local shaped = require("../transfers/shaped")
local worldSide = require("./worldSide")

local SAMPLE: ShopTypes.Vouchers = { aim = "", held = {} }

local function redeemVouchers(stage: TradeTypes.Stage, node: TradeTypes.Node, userId: number): { ShopTypes.Redemption }
    local started: { ShopTypes.Redemption } = {}
    local data = if node.server.status() == "running" then node.base.core.read(userId, "vouchers") else nil
    if data == nil then
        return started
    end
    -- The purchases of each world, in a fixed order.
    local held = shaped(SAMPLE, data).held
    local byWorld: { [string]: { string } } = {}
    local worldIds: { string } = {}
    for purchaseId, worldId in held do
        if byWorld[worldId] == nil then
            byWorld[worldId] = {}
            table.insert(worldIds, worldId)
        end
        table.insert(byWorld[worldId], purchaseId)
    end
    table.sort(worldIds)
    for _, worldId in worldIds do
        local core, worlds = worldSide(node, worldId)
        local session = worlds[worldId]
        if session ~= nil and core.host.isHeld(session) then
            local id = stage.world.nextId("redeem")
            local purchaseIds = byWorld[worldId]
            table.sort(purchaseIds)
            local steps: { KuraTypes.OperationStep } = {}
            for _, purchaseId in purchaseIds do
                local spend: ShopTypes.SpendArgs = { id = purchaseId, world = worldId }
                local boost: ShopTypes.BoostArgs = { id = purchaseId, by = id }
                local onBuyer: KuraTypes.OperationStep =
                    { kind = "operation", id = userId, operation = "Voucher.spend", args = spend }
                local onWorld: KuraTypes.OperationStep =
                    { kind = "operation", id = worldId, operation = "Boost.add", args = boost }
                table.insert(steps, onBuyer)
                table.insert(steps, onWorld)
            end
            local redemption: ShopTypes.Redemption =
                { id = id, purchases = purchaseIds, world = worldId, pending = node.transact(steps) }
            table.insert(stage.shop.redemptions, redemption)
            table.insert(started, redemption)
        end
    end
    return started
end

return redeemVouchers
