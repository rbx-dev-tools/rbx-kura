-- Applies the orders of a `meta.orders` zone to the session that holds the record (design 33.1),
-- at its load and after each saved write of its owner. Never yields. The orders go by their place
-- in the zone, then by id, so a hold and its lift keep their sequence and every server runs the
-- same record the same way. An order whose id is done in memory was applied already and only
-- waits for the write that removes it. One left for later stops the ones after it, so the order
-- is kept; it is still in the key and comes back with the next save.
--
-- `zone` is the zone as a committed write of this session saw it, or as the load found it.
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local applyOrder = require("./applyOrder")
local readNumbers = require("../../libraries/readNumbers")
local readOrders = require("./readOrders")

type Entry = { id: string, order: OrdersTypes.SupportOrder }

local function applyOrders(state: OrdersTypes.State, session: PlayerDataTypes.Session, zone: unknown)
    local entries: { Entry } = {}
    for id, order in readOrders(zone) do
        table.insert(entries, { id = id, order = order })
    end
    if #entries == 0 then
        return
    end
    table.sort(entries, function(a: Entry, b: Entry): boolean
        if a.order.seq ~= b.order.seq then
            return a.order.seq < b.order.seq
        end
        return a.id < b.id
    end)
    local host = state.host
    for _, entry in entries do
        local done = readNumbers(host.zone(session, OrdersFormat.ZONE_DONE))
        if done[entry.id] == nil and applyOrder(state, session, entry.id, entry.order) == "Later" then
            return
        end
    end
end

return applyOrders
