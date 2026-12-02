-- The grant of a gift product's receipt (design 32.6, requirement A33): run by the receipts module
-- inside `host.within`, so it never yields and what it changes leaves in the same write as the
-- purchase id (T5).
--
--   1. The buyer's record holds no intent for the product: false, nothing changed. The receipt
--      answers `NotProcessedYet` and the platform asks again: a purchase is never sent to a
--      receiver the buyer did not choose, nor granted to the buyer instead.
--   2. `inbox.send` from the buyer to the receiver, with the arguments `argsOf` builds. A send the
--      inbox refused changed nothing: false, and the platform asks again.
--   3. The intent is removed, in the same change of memory as the outbox entry: a later purchase
--      of the product needs a new `prepareAsync`. True.
--
-- The receipt is granted once because the receipts module records its purchase id with the
-- outbox entry, whatever the handler does after; the receiver is credited once because the inbox
-- delivers each entry exactly once (T3), on this server, another one, or at the receiver's next load.
local GiftFormat = require("./GiftFormat")
local GiftTypes = require("./GiftTypes")
local ReceiptTypes = require("../receipts/ReceiptTypes")
local readIntents = require("./readIntents")

local function grantGift(
    context: GiftTypes.Context,
    product: GiftTypes.GiftProduct,
    receipt: ReceiptTypes.ReceiptInfo
): boolean
    local host = context.host
    local report = host.services.report
    local session = host.sessionOf(host.recordOf(receipt.PlayerId))
    if session == nil then
        return false
    end
    local intents = readIntents(host.zone(session, GiftFormat.ZONE))
    local key = tostring(receipt.ProductId)
    local intent = intents[key]
    if intent == nil then
        report.warn(
            `gifts: the purchase {receipt.PurchaseId} of the product {receipt.ProductId} has no receiver chosen`
        )
        report.count(GiftFormat.COUNT_NO_INTENT, 1)
        return false
    end
    local sent = context.inbox.send(receipt.PlayerId, intent.to, product.transfer, product.argsOf(receipt, intent.to))
    if sent.status() == "failed" then
        local result = sent.result()
        local reason = if result ~= nil and not result.ok then result.reason else "Failed"
        report.warn(`gifts: the purchase {receipt.PurchaseId} could not be sent: {reason}`)
        report.count(GiftFormat.COUNT_SEND_REFUSED, 1)
        return false
    end
    intents[key] = nil
    host.setZone(session, GiftFormat.ZONE, intents)
    report.count(GiftFormat.COUNT_SENT, 1)
    return true
end

return grantGift
