-- Places one order in a record's key through Open Cloud (design 33.1), as `placeOrder` does in a
-- server: the same checks before any request, the same pure transform (`orderTransform`), the same
-- answers. Yields.
--
-- Open Cloud has no `UpdateAsync`, so the tool runs the transform itself: it reads the entry with
-- its etag, runs the transform on that value, and writes the result only if the entry is still
-- the one it read. A write the service refuses sends the tool back to a fresh read, a bounded
-- number of times. A refusal is believed to be a conflict only when that read finds the entry
-- changed: refused twice against the same entry, the call stops. Every read is a fresh one, so a
-- refusal the transform decides (a duplicate, a quota, a record it cannot read) is final.
--
-- The record is never written over when it cannot be read ("Corrupt", "NewerData") or is erased:
-- the transform decides nothing then, and nothing is sent. The API key goes into the headers of
-- the requests and into no answer.
local CloudOrderFormat = require("./CloudOrderFormat")
local CloudOrderTypes = require("./CloudOrderTypes")
local KuraTypes = require("../../src/KuraTypes")
local OrdersFormat = require("../../modules/orders/OrdersFormat")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local answerPlacement = require("../../modules/orders/answerPlacement")
local checkOrder = require("../../modules/orders/checkOrder")
local orderTransform = require("../../modules/orders/orderTransform")
local readEntry = require("./readEntry")
local redact = require("../../bench/cloud/redact")
local serde = require("@lune/serde")
local stampWritten = require("../../src/core/record/stampWritten")
local writeEntry = require("./writeEntry")

-- The version a write was conditioned on: the etag of the entry, or this for an absent one.
local ABSENT = "(absent)"

local function encodeJson(value: unknown): string
    return serde.encode("json", value)
end

local function sendCloudOrder(
    call: CloudOrderTypes.CloudCall,
    orderId: string,
    order: OrdersTypes.SupportOrder
): KuraTypes.Result<nil>
    local function failed(detail: string): KuraTypes.Result<nil>
        return { ok = false, reason = "SaveFailed", detail = redact(detail, { call.apiKey }) }
    end
    local target = call.target
    if
        string.match(target.universeId, "^%d+$") == nil
        or string.match(target.store, CloudOrderFormat.NAME_PATTERN) == nil
        or string.match(target.key, CloudOrderFormat.NAME_PATTERN) == nil
    then
        return { ok = false, reason = "Invalid", detail = "the universe, the store or the key is not a name" }
    end
    local limits: OrdersTypes.Limits = call.limits
        or {
            maxPending = OrdersFormat.ORDERS_MAX_PENDING,
            maxPerSender = OrdersFormat.ORDERS_MAX_PER_SENDER,
            maxBytes = OrdersFormat.ORDER_MAX_BYTES,
        }
    local reason: KuraTypes.Reason?, detail: string? = checkOrder(order, orderId, limits, encodeJson)
    if reason ~= nil then
        return { ok = false, reason = reason, detail = detail }
    end

    local refusedOn: string? = nil
    local refusal = ""
    for _ = 1, CloudOrderFormat.WRITE_TRIES do
        local read = readEntry(call)
        local value: unknown, info = nil, nil
        local version = ABSENT
        if read.kind == "Failed" then
            return failed(read.detail)
        elseif read.kind == "Found" then
            value, info, version = read.value, read.info, read.etag
        end
        if refusedOn == version then
            return failed(`the write was refused and the entry did not change: {refusal}`)
        end

        local seen: OrdersTypes.PlaceSeen = {}
        local newValue, userIds, metadata = orderTransform(orderId, order, limits, stampWritten(), seen)(value, info)
        if seen.problem ~= nil then
            return failed(`the placing transform threw: {seen.problem}`)
        elseif seen.decision == nil then
            return failed("the transform never ran")
        end
        local decision: OrdersTypes.PlaceDecision = seen.decision or "Corrupt"
        if decision ~= "Added" then
            return answerPlacement(decision, limits)
        end

        local outcome, problem = writeEntry(call, read, newValue, userIds or {}, metadata or {})
        if outcome == "Written" then
            return answerPlacement("Added", limits)
        elseif outcome == "Failed" then
            return failed(problem)
        end
        refusedOn, refusal = version, problem
    end
    return failed(`the entry changed under {CloudOrderFormat.WRITE_TRIES} writes in a row: {refusal}`)
end

return sendCloudOrder
