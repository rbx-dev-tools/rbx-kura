-- What each zone of the module becomes in a write of the owner (design 4.2, 33.1). Pure, never
-- yields, and reads the snapshot of the save, never the live memory.
--
--   orders          the stored one, without the orders the snapshot counts as done. The save never
--                   takes this zone from memory: tools and other servers add to it, and an order
--                   leaves it only in the write that carries its effect and its id among the done
--   ordersDone      the stored ids and the snapshot's together, the most recent kept (receipts)
--   ordersRefused   the snapshot's: an owner zone, already bounded
--   hold            the snapshot's: an owner zone
--
-- A zone with nothing in it is removed from the record.
local OrdersFormat = require("./OrdersFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local asTable = require("../../libraries/asTable")
local keepNewest = require("../../libraries/keepNewest")
local readNumbers = require("../../libraries/readNumbers")

local function orAbsent(zone: { [unknown]: unknown }): unknown
    if next(zone) == nil then
        return nil
    end
    return zone
end

local function mergeOrders(zone: string, stored: unknown, memory: unknown, save: PlayerDataTypes.SaveContext): unknown
    if zone == OrdersFormat.ZONE_DONE then
        local done = readNumbers(stored)
        for id, number in readNumbers(memory) do
            done[id] = math.max(number, done[id] or 0)
        end
        if next(done) == nil then
            return nil
        end
        return keepNewest(done, OrdersFormat.DONE_KEPT)
    elseif zone ~= OrdersFormat.ZONE_ORDERS then
        local owned = asTable(memory)
        return if owned ~= nil then orAbsent(owned) else nil
    end
    local done = readNumbers(save.memory[OrdersFormat.ZONE_DONE])
    local orders: { [unknown]: unknown } = {}
    local entries: { [unknown]: unknown } = asTable(stored) or {}
    for id, value in entries do
        -- What this build cannot read is kept: another build may know it.
        if type(id) ~= "string" or done[id] == nil then
            orders[id] = value
        end
    end
    return orAbsent(orders)
end

return mergeOrders
