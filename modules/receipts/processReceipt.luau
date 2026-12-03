-- Answers one call of ProcessReceipt (design 11.2, requirement T5). Yields while the save runs.
--
--   1. The server is closing, the buyer has no session here, value cannot move:
--      NotProcessedYet. Nothing is granted on a record this server may not hold any more.
--   2. The purchase id is in the receipts known to be in the key: PurchaseGranted, no grant.
--   3. The purchase id is in memory and not known saved: no second grant, go to 5.
--   4. Grant in memory and record the purchase id in the zone, with no yield between the two:
--      they are one change of memory, so one snapshot and one write carry both. A grant that
--      yields is stopped where it stands (`callGame`, through `host.within`), and one that
--      raises is caught: NotProcessedYet. If it had changed nothing, no purchase id is
--      recorded; if it had already changed the data or a zone (a gift in the outbox), its
--      purchase id is kept with the change. A save the grant started waits for the purchase id
--      before it takes its snapshot (`host.within`), so no write carries one without the other.
--   5. Save. `Saved`, by a write that carried the purchase id: PurchaseGranted. Anything else:
--      NotProcessedYet, and the platform asks again.
--
-- A grant that cannot land is never acknowledged. When the save was `Unknown` and had landed, the
-- replay finds the id through step 2 once a transform saw it, or through step 3 and a save that
-- answers `Saved`. When the session is lost, the grant goes with its memory, and the next owner
-- starts from what the key holds.
local Kura = require("./roblox_packages/Kura")
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local warnMisrouted = require("./warnMisrouted")
local failureVerb = Kura.internal.failureVerb
local keepNewest = Kura.internal.keepNewest
local readNumbers = Kura.internal.readNumbers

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
        if context.grants[receipt.ProductId] == nil then
            -- A store that never holds the buyer (its worlds) may still have been handed the receipt.
            warnMisrouted(context, receipt)
        end
        return "NotProcessedYet"
    end

    if state.saved[purchaseId] then
        report.count(ReceiptFormat.COUNT_REPLAYED, 1)
        return "PurchaseGranted"
    end

    if readNumbers(host.zone(session, ReceiptFormat.ZONE))[purchaseId] == nil then
        local grant = context.grants[receipt.ProductId]
        if grant == nil then
            report.warn(`receipts: no handler for the product {receipt.ProductId}`)
            warnMisrouted(context, receipt)
            report.count(ReceiptFormat.COUNT_NO_HANDLER, 1)
            return "NotProcessedYet"
        end
        -- A grant is a `receipt` for the core: no `allow` hook refuses a purchase already paid (A14).
        -- It runs through the yield check: a grant that yields is stopped where it yields, so no
        -- save can take its changes without the purchase id (A12). The purchase id is kept in
        -- `settle`, before any save the grant started takes its snapshot: a gift the grant sent
        -- (`inbox.send` asks a save at once) leaves in the same write as its purchase id.
        local given: unknown = false
        local kept = false
        host.within("receipt", function()
            given = grant(receipt)
        end, function(failure: Kura.Failure?, moved: boolean)
            if failure ~= nil then
                local verb = failureVerb(failure.kind)
                report.warn(`receipts: the grant of the product {receipt.ProductId} {verb}: {failure.traceback}`)
            end
            if (failure ~= nil or given ~= true) and not moved then
                return
            elseif failure ~= nil or given ~= true then
                -- The grant changed the memory before it failed or refused: its purchase id is
                -- kept with what it changed, so a replay of the receipt never grants it again.
                report.warn(`receipts: the grant of the product {receipt.ProductId} failed after it changed the data`)
                report.count(ReceiptFormat.COUNT_PARTIAL_GRANT, 1)
            end
            -- A new table: a zone is replaced, never changed in place.
            local memory = readNumbers(host.zone(session, ReceiptFormat.ZONE))
            memory[purchaseId] = state.next
            state.next += 1
            host.setZone(session, ReceiptFormat.ZONE, keepNewest(memory, context.kept))
            kept = true
        end)
        if not kept then
            report.count(ReceiptFormat.COUNT_GRANT_REFUSED, 1)
            return "NotProcessedYet"
        end
    end

    -- The snapshot of this save is taken after the call, so it holds the grant and its receipt.
    -- It only counts when a write of this very session carried the purchase id: `afterSave` then
    -- marked it, before the save answered.
    local outcome = host.saveAsync(session)
    if outcome == "Saved" and state.saved[purchaseId] then
        report.count(ReceiptFormat.COUNT_GRANTED, 1)
        return "PurchaseGranted"
    end
    report.count(ReceiptFormat.COUNT_NOT_SAVED, 1)
    return "NotProcessedYet"
end

return processReceipt
