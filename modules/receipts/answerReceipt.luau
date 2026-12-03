-- The answer to one receipt, whichever entry point delivered it (`ProcessReceipt` or a handler
-- bound with `BindReceiptHandler`): `processReceipt`, then, when the game asked for it
-- (`retrySaves`), the save of a purchase granted in memory is tried again inside the same call
-- (review item 4, the retry a game wrote around ProcessReceipt). Yields.
--
-- A retry only saves: the grant is in memory with its purchase id, so no second grant can happen,
-- and it stops as soon as this server no longer holds the session that granted it, or is closing.
-- The purchase is acknowledged by `processReceipt` itself, which finds the id saved.
local Kura = require("./roblox_packages/Kura")
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local processReceipt = require("./processReceipt")
local readNumbers = Kura.internal.readNumbers

local function answerReceipt(context: ReceiptTypes.Context, receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Answer
    local answer: ReceiptTypes.Answer = processReceipt(context, receipt)
    local host = context.host
    local tried = 0
    while answer == "NotProcessedYet" and tried < context.retrySaves do
        local session = host.sessionOf(host.recordOf(receipt.PlayerId))
        if session == nil or host.closing() then
            return answer
        end
        if readNumbers(host.zone(session, ReceiptFormat.ZONE))[receipt.PurchaseId] == nil then
            -- Nothing was granted: there is nothing to save, and the refusal stands.
            return answer
        end
        tried += 1
        host.services.report.count(ReceiptFormat.COUNT_RETRIED, 1)
        host.services.tasks.wait(ReceiptFormat.RETRY_SECONDS)
        if host.sessionOf(host.recordOf(receipt.PlayerId)) ~= session or host.closing() then
            return answer
        end
        host.saveAsync(session)
        answer = processReceipt(context, receipt)
    end
    return answer
end

return answerReceipt
