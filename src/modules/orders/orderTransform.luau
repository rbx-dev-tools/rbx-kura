-- Write 3 of the orders: the `UpdateAsync` transform that adds an order to `meta.orders` of a
-- record this server may not hold (design 6.3, 33.1). It records what its last run decided in
-- `seen`, returns the key info it was given, and turns an error into a cancel with a reason,
-- because a transform that throws cancels silently and is not run again. The stored value is
-- folded first (`foldClock`, A20): an order carries the stamp of the owner write before it.
local OrdersTypes = require("./OrdersTypes")
local RecordTypes = require("../../core/record/RecordTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local carryKeyInfo = require("../../core/record/carryKeyInfo")
local decideOrder = require("./decideOrder")
local foldClock = require("../../core/record/foldClock")
local safeRun = require("../../libraries/safeRun")
local writeRecord = require("../../core/record/writeRecord")

local function orderTransform(
    orderId: string,
    order: OrdersTypes.SupportOrder,
    limits: OrdersTypes.Limits,
    written: RecordTypes.Written,
    seen: OrdersTypes.PlaceSeen
): ServiceTypes.Transform
    return function(value: unknown, info: ServiceTypes.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
        local decision: OrdersTypes.PlaceDecision, record: RecordTypes.Record? = "Corrupt", nil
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
