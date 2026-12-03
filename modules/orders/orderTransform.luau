-- Write 3 of the orders: the `UpdateAsync` transform that adds an order to `meta.orders` of a
-- record this server may not hold (design 6.3, 33.1). It records what its last run decided in
-- `seen`, returns the key info it was given, and turns an error into a cancel with a reason,
-- because a transform that throws cancels silently and is not run again. The stored value is
-- folded first (`foldClock`, A20): an order carries the stamp of the owner write before it.
local Kura = require("./roblox_packages/Kura")
local OrdersTypes = require("./OrdersTypes")
local decideOrder = require("./decideOrder")
local carryKeyInfo = Kura.internal.carryKeyInfo
local foldClock = Kura.internal.foldClock
local safeRun = Kura.internal.safeRun
local writeRecord = Kura.internal.writeRecord

local function orderTransform(
    orderId: string,
    order: OrdersTypes.SupportOrder,
    limits: OrdersTypes.Limits,
    written: Kura.RecordWritten,
    seen: OrdersTypes.PlaceSeen
): Kura.Transform
    return function(value: unknown, info: Kura.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
        local decision: OrdersTypes.PlaceDecision, record: Kura.StoredRecord? = "Corrupt", nil
        local failure = safeRun(function()
            decision, record = decideOrder(foldClock(value, info), orderId, order, limits, written)
        end)
        seen.problem = if failure ~= nil then failure.traceback else nil
        seen.decision = decision
        if record == nil or seen.problem ~= nil then
            return nil, nil, nil
        end
        local userIds, metadata = carryKeyInfo(info, nil)
        return writeRecord(record), userIds, metadata
    end
end

return orderTransform
