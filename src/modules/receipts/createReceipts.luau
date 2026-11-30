-- The receipts module (design 11.2, requirement T5): a plug-in of the core that keeps the
-- purchase ids of a record in its zone `receipts`, and the function a game gives to
-- ProcessReceipt. Create it before any record is loaded.
--
--   local receipts = createReceipts(playerData)
--   receipts.handle(COINS_PRODUCT, grantCoins, function(receipt) return { amount = 500 } end)
--   MarketplaceService.ProcessReceipt = function(receipt)
--       return Enum.ProductPurchaseDecision[receipts.process(receipt)]
--   end
--
-- The purchase id and the grant go in the same write, and the answer is PurchaseGranted only
-- after that write is `Saved`: the pattern is ProfileStore's (MadStudio), made safe by an awaited
-- save as in Scribe (ericplane). The shop closes with the channel `shop` of the core's `allow`,
-- which the switches module answers (X1).
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local mergeReceipts = require("./mergeReceipts")
local processReceipt = require("./processReceipt")
local readReceipts = require("./readReceipts")

type Session = PlayerDataTypes.Session

local function createReceipts(
    playerData: PlayerDataTypes.PlayerData,
    config: ReceiptTypes.Config?
): ReceiptTypes.Receipts
    local host = playerData.host
    local kept = (config and config.kept) or ReceiptFormat.RECEIPTS_KEPT
    local states: { [string]: ReceiptTypes.SessionState } = {}
    local grants: { [number]: ReceiptTypes.Grant } = {}
    local context: ReceiptTypes.Context = { host = host, states = states, grants = grants, kept = kept }

    host.register({
        name = ReceiptFormat.PLUGIN_NAME,
        movesValue = true,
        zones = { ReceiptFormat.ZONE },
        -- The union of the stored receipts and of the snapshot's, trimmed to the most recent: a
        -- write never removes a receipt the key holds.
        merge = function(_: string, stored: unknown, memory: unknown, _: PlayerDataTypes.SaveContext): unknown
            return mergeReceipts(stored, memory, kept)
        end,
        -- A saved write holds what its transform saw and what its snapshot carried.
        afterSave = function(
            session: Session,
            outcome: PlayerDataTypes.SaveOutcome,
            seen: { [string]: unknown },
            save: PlayerDataTypes.SaveContext
        )
            local state = states[session.sessionId]
            if state ~= nil and outcome == "Saved" then
                local inKey: { [string]: number } = mergeReceipts(
                    seen[ReceiptFormat.ZONE],
                    save.memory[ReceiptFormat.ZONE],
                    kept
                ) or {}
                for purchaseId in inKey do
                    state.saved[purchaseId] = true
                end
            end
        end,
        resolveOnLoad = function(session: Session, seen: { [string]: unknown }): boolean
            local saved: { [string]: boolean } = {}
            local last = 0
            for purchaseId, order in readReceipts(seen[ReceiptFormat.ZONE]) do
                saved[purchaseId] = true
                last = math.max(last, order)
            end
            states[session.sessionId] = { saved = saved, next = last + 1 }
            return true
        end,
    })
    host.ended(function(session: Session)
        states[session.sessionId] = nil
    end)

    local function handleWith(productId: number, grant: ReceiptTypes.Grant)
        if grants[productId] ~= nil then
            error(`receipts: the product {productId} already has a handler`, 2)
        end
        grants[productId] = grant
    end

    local function handle<A, R>(
        productId: number,
        operation: PlayerDataTypes.Operation<A, R>,
        argsOf: (receipt: ReceiptTypes.ReceiptInfo) -> A
    )
        handleWith(productId, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            return playerData.apply(receipt.PlayerId, operation, argsOf(receipt)).ok
        end)
    end

    return {
        handle = handle,
        -- A purchase for someone else, or outside the profile, is a transfer whose debit is empty
        -- (design 11.2, 11.3): the grant given here calls `inbox.send`, which puts the outbox
        -- entry in the buyer's memory, so the entry and the receipt leave in the same write, and
        -- the delivery then follows T3.
        handleWith = handleWith,
        process = function(receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Answer
            return processReceipt(context, receipt)
        end,
    }
end

return createReceipts
