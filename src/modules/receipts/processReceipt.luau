-- Answers one call of ProcessReceipt (design 11.2, requirement T5). Yields while the save runs.
--
--   1. The server is closing, the shop is off, the buyer has no session here or value is frozen:
--      NotProcessedYet. Nothing is granted on a record this server may not hold any more.
--   2. The purchase id is in the receipts known to be in the key: PurchaseGranted, no grant.
--   3. The purchase id is in memory and not known saved: no second grant, go to 5.
--   4. Grant in memory and record the purchase id, with no yield between the two: they are one
--      change of memory, so one snapshot and one write carry both.
--   5. Save. `Saved`: PurchaseGranted. Anything else: NotProcessedYet, and the platform asks again.
--
-- A grant that cannot land is never acknowledged. When the save was `Unknown` and had landed, the
-- replay finds the id through step 2 once a transform saw it, or through step 3 and a save that
-- answers `Saved`. When the session is lost, the grant goes with its memory, and the next owner
-- starts from what the key holds.
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local trimReceipts = require("./trimReceipts")

local function processReceipt(context: ReceiptTypes.Context, receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Answer
    local userId, purchaseId = receipt.PlayerId, receipt.PurchaseId

    if context.isClosing() or not context.shopOpen() then
        context.count(ReceiptFormat.COUNT_CLOSED, 1)
        return "NotProcessedYet"
    end
    local state = context.states[userId]
    if state == nil or not context.host.exitsOpen(userId) then
        context.count(ReceiptFormat.COUNT_FROZEN, 1)
        return "NotProcessedYet"
    end

    if state.saved[purchaseId] then
        context.count(ReceiptFormat.COUNT_REPLAYED, 1)
        return "PurchaseGranted"
    end

    if state.memory[purchaseId] == nil then
        local grant = context.grants[receipt.ProductId]
        if grant == nil then
            context.warn(`receipts: no handler for the product {receipt.ProductId}`)
            context.count(ReceiptFormat.COUNT_NO_HANDLER, 1)
            return "NotProcessedYet"
        end
        local ok, granted = pcall(grant, receipt)
        if not ok then
            context.warn(`receipts: the grant of the product {receipt.ProductId} raised: {tostring(granted)}`)
        end
        if not ok or granted ~= true then
            context.count(ReceiptFormat.COUNT_GRANT_REFUSED, 1)
            return "NotProcessedYet"
        end
        state.memory[purchaseId] = state.next
        state.next += 1
        state.memory = trimReceipts(state.memory, context.kept)
    end

    local outcome = context.host.saveAsync(userId)
    -- The save is asked for by id, and the call yielded: it only counts when the session it
    -- saved is still the one that holds the grant.
    if outcome == "Saved" and context.states[userId] == state and state.memory[purchaseId] ~= nil then
        state.saved[purchaseId] = true
        context.count(ReceiptFormat.COUNT_GRANTED, 1)
        return "PurchaseGranted"
    end
    context.count(ReceiptFormat.COUNT_NOT_SAVED, 1)
    return "NotProcessedYet"
end

return processReceipt
