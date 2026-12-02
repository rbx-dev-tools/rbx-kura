-- Adds one order to the key of a record and says what became of it (design 33.1, write 3 of 6.3).
-- Yields. Needs no session and no lock: any server, or a tool with the same ports, calls it.
--
-- A transform that cancels has only given an opinion about this server's read cache (design 6.5,
-- requirement P7). So a cancel is believed only when the same decision is made on a fresh read;
-- when the fresh read contradicts it, the cache was stale and the call is sent again: the rule of
-- the inbox's deposit. A call that raises may have landed: it answers "SaveFailed", and the next
-- try with the same id answers "Duplicate".
local NamingTypes = require("../../core/naming/NamingTypes")
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local decideOrder = require("./decideOrder")
local orderTransform = require("./orderTransform")
local safeRun = require("../../libraries/safeRun")
local stampWritten = require("../../core/record/stampWritten")

local function answer(decision: OrdersTypes.PlaceDecision, detail: string?): PlayerDataTypes.Result<nil>
    if decision == "Added" then
        return { ok = true, value = nil }
    elseif decision == "AlreadyThere" or decision == "AlreadyDone" then
        return { ok = false, reason = "Duplicate", detail = decision }
    elseif decision == "Full" then
        return { ok = false, reason = "TooMany", detail = detail }
    elseif decision == "Erased" then
        return { ok = false, reason = "Erased" }
    elseif decision == "NewerData" then
        return { ok = false, reason = "NewerData" }
    end
    return { ok = false, reason = "Corrupt", detail = detail }
end

local function failed(detail: string): PlayerDataTypes.Result<nil>
    return { ok = false, reason = "SaveFailed", detail = detail }
end

local function placeOrder(
    services: ServiceTypes.Services,
    place: NamingTypes.Name,
    orderId: string,
    order: OrdersTypes.SupportOrder,
    limits: OrdersTypes.Limits
): PlayerDataTypes.Result<nil>
    local written = stampWritten(services)
    local store = services.dataStores.get(place.store)
    for _ = 1, OrdersFormat.PLACE_CONFIRM_TRIES do
        local seen: OrdersTypes.PlaceSeen = {}
        local transform = orderTransform(orderId, order, limits, written, seen)
        local returned: unknown = nil
        local raised = safeRun(function()
            returned = store:UpdateAsync(place.key, transform)
        end)
        if raised ~= nil then
            return failed(raised.message)
        end
        local decision = seen.decision
        if decision == nil then
            return failed("the transform never ran")
        elseif decision == "Added" then
            -- The call returns what the key now holds: nil would mean the write was dropped.
            return if returned ~= nil then answer("Added", nil) else failed("the write was dropped")
        elseif seen.problem ~= nil then
            services.report.warn(`orders: the placing transform threw: {seen.problem}`)
            return failed(seen.problem)
        end

        local confirmed: OrdersTypes.PlaceDecision = "Corrupt"
        local unread = safeRun(function()
            local fresh = services.dataStores.getFresh(place.store, place.key)
            confirmed = decideOrder(fresh, orderId, order, limits, written)
        end)
        if unread ~= nil then
            return failed(unread.message)
        elseif confirmed ~= "Added" then
            return answer(confirmed, `{limits.maxPending} pending, {limits.maxPerSender} per sender`)
        end
        -- The cached value said no and the key says yes: send the call again.
    end
    return failed("the read cache kept contradicting the key")
end

return placeOrder
