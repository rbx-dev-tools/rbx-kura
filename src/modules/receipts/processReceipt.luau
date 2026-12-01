-- Answers one call of ProcessReceipt (design 11.2, requirement T5). Yields while the save runs.
--
--   1. The server is closing, the buyer has no session here, value cannot move or the shop is off:
--      NotProcessedYet. Nothing is granted on a record this server may not hold any more.
--   2. The purchase id is in the receipts known to be in the key: PurchaseGranted, no grant.
--   3. The purchase id is in memory and not known saved: no second grant, go to 5.
--   4. Grant in memory and record the purchase id in the zone, with no yield between the two:
--      they are one change of memory, so one snapshot and one write carry both. A grant that
--      yields is stopped where it stands (`runGrant`), and one that raises is caught: either
--      way NotProcessedYet, and no purchase id is recorded.
--   5. Save. `Saved`, by a write that carried the purchase id: PurchaseGranted. Anything else:
--      NotProcessedYet, and the platform asks again.
--
-- A grant that cannot land is never acknowledged. When the save was `Unknown` and had landed, the
-- replay finds the id through step 2 once a transform saw it, or through step 3 and a save that
-- answers `Saved`. When the session is lost, the grant goes with its memory, and the next owner
-- starts from what the key holds.
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local readReceipts = require("./readReceipts")
local runGrant = require("./runGrant")
local trimReceipts = require("./trimReceipts")

local function processReceipt(context: ReceiptTypes.Context, receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Answer
    local host = context.host
    local report = host.services.report
    local purchaseId = receipt.PurchaseId

    if host.closing() then
        report.count(ReceiptFormat.COUNT_CLOSED, 1)
        return "NotProcessedYet"
    end
    local session = host.sessionOf(host.recordOf(receipt.PlayerId))
    local state = if session ~= nil then context.states[session.sessionId] else nil
    if session == nil or state == nil or not host.canMoveValue(session) then
        report.count(ReceiptFormat.COUNT_NOT_CONFIRMED, 1)
        return "NotProcessedYet"
    elseif host.allow(session, ReceiptFormat.CHANNEL) ~= nil then
        report.count(ReceiptFormat.COUNT_CLOSED, 1)
        return "NotProcessedYet"
    end

    if state.saved[purchaseId] then
        report.count(ReceiptFormat.COUNT_REPLAYED, 1)
        return "PurchaseGranted"
    end

    if readReceipts(host.zone(session, ReceiptFormat.ZONE))[purchaseId] == nil then
        local grant = context.grants[receipt.ProductId]
        if grant == nil then
            report.warn(`receipts: no handler for the product {receipt.ProductId}`)
            report.count(ReceiptFormat.COUNT_NO_HANDLER, 1)
            return "NotProcessedYet"
        end
        -- A grant that raises or yields gave nothing the module can count on: nothing is recorded.
        local granted = runGrant(host, grant, receipt)
        if not granted.ok then
            local how = if granted.failure.kind == "Yielded" then "yielded" else "raised"
            report.warn(`receipts: the grant of the product {receipt.ProductId} {how}: {granted.failure.traceback}`)
            report.count(
                if granted.failure.kind == "Yielded"
                    then ReceiptFormat.COUNT_GRANT_YIELDED
                    else ReceiptFormat.COUNT_GRANT_RAISED,
                1
            )
        end
        if not granted.ok or granted.value ~= true then
            report.count(ReceiptFormat.COUNT_GRANT_REFUSED, 1)
            return "NotProcessedYet"
        end
        -- A new table: a zone is replaced, never changed in place.
        local memory = readReceipts(host.zone(session, ReceiptFormat.ZONE))
        memory[purchaseId] = state.next
        state.next += 1
        host.setZone(session, ReceiptFormat.ZONE, trimReceipts(memory, context.kept))
    end

    -- The snapshot of this save is taken after the call, so it holds the grant and its receipt.
    -- It only counts when a write of this very session carried the purchase id: `afterSave` then
    -- marked it, before the save answered.
    local outcome = host.save(session)
    if outcome == "Saved" and state.saved[purchaseId] then
        report.count(ReceiptFormat.COUNT_GRANTED, 1)
        return "PurchaseGranted"
    end
    report.count(ReceiptFormat.COUNT_NOT_SAVED, 1)
    return "NotProcessedYet"
end

return processReceipt
