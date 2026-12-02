-- The answer of a placement from what the placing transform decided (design 33.1): the one table
-- of reasons, shared by `placeOrder` in a server and by the Open Cloud tool (`tools/orders`), so
-- both answer the same thing for the same record. Pure. The detail of a refusal names the quotas.
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

local function answerPlacement(
    decision: OrdersTypes.PlaceDecision,
    limits: OrdersTypes.Limits
): PlayerDataTypes.Result<nil>
    local detail = `{limits.maxPending} pending, {limits.maxPerSender} per sender`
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

return answerPlacement
