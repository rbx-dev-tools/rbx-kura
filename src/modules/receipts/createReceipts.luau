-- The receipts module (design 11.2, requirement T5): a plug-in of the core that keeps the
-- purchase ids of a record in its zone `receipts`, and the function a game gives to
-- ProcessReceipt. Create it before any record is loaded: a session loaded earlier has no
-- receipts in memory, and its purchases are answered NotProcessedYet.
--
--   local receipts = createReceipts(playerData, { shopOpen = function() return switches.get("shop") end })
--   receipts.handle(COINS_PRODUCT, grantCoins, function(receipt) return { amount = 500 } end)
--   MarketplaceService.ProcessReceipt = function(receipt)
--       return Enum.ProductPurchaseDecision[receipts.process(receipt)]
--   end
--
-- The purchase id and the grant go in the same write, and the answer is PurchaseGranted only
-- after that write is `Saved`: the pattern is ProfileStore's (MadStudio), made safe by an awaited
-- save as in Scribe (ericplane).
local PluginTypes = require("../PluginTypes")
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local mergeReceipts = require("./mergeReceipts")
local processReceipt = require("./processReceipt")
local readReceipts = require("./readReceipts")

local function warnNothing(_message: string) end

local function countNothing(_name: string, _amount: number) end

local function createReceipts(host: ReceiptTypes.Host, config: ReceiptTypes.Config?): ReceiptTypes.Receipts
    local settings: ReceiptTypes.Config = config or {}
    local kept = settings.kept or ReceiptFormat.RECEIPTS_KEPT
    local shopOpen = settings.shopOpen
    local closing = false
    local states: { [ReceiptTypes.Id]: ReceiptTypes.SessionState } = {}
    local grants: { [number]: ReceiptTypes.Grant } = {}

    local context: ReceiptTypes.Context = {
        host = host,
        states = states,
        grants = grants,
        shopOpen = function(): boolean
            return shopOpen == nil or shopOpen()
        end,
        isClosing = function(): boolean
            return closing
        end,
        warn = settings.warn or warnNothing,
        count = settings.count or countNothing,
        kept = kept,
    }

    -- The state of exactly that session: a late call about an older one finds nothing.
    local function stateOf(session: PluginTypes.Session): ReceiptTypes.SessionState?
        local state = states[session.id]
        if state ~= nil and state.sessionId == session.sessionId then
            return state
        end
        return nil
    end

    host.plug({
        name = ReceiptFormat.PLUGIN_NAME,
        zones = { ReceiptFormat.ZONE },
        snapshot = function(session: PluginTypes.Session, _zone: string): unknown
            local state = stateOf(session)
            return if state ~= nil then table.clone(state.memory) else nil
        end,
        merge = function(_zone: string, stored: unknown, memory: unknown, _save: PluginTypes.SaveContext): unknown
            return mergeReceipts(stored, memory, kept)
        end,
        afterSave = function(
            session: PluginTypes.Session,
            outcome: PluginTypes.SaveOutcome,
            seen: { [string]: unknown }
        )
            local state = stateOf(session)
            if state ~= nil and outcome == "Saved" then
                for purchaseId in readReceipts(seen[ReceiptFormat.ZONE]) do
                    state.saved[purchaseId] = true
                end
            end
        end,
        resolveOnLoad = function(session: PluginTypes.Session, seen: { [string]: unknown }): boolean
            local memory = readReceipts(seen[ReceiptFormat.ZONE])
            local saved: { [string]: boolean } = {}
            local last = 0
            for purchaseId, order in memory do
                saved[purchaseId] = true
                last = math.max(last, order)
            end
            states[session.id] = { sessionId = session.sessionId, memory = memory, saved = saved, next = last + 1 }
            return true
        end,
        -- No purchase starts once the server closes: the release that follows carries the grants
        -- already in memory, and their receipts are answered by the next server (E4).
        beforeClose = function()
            closing = true
        end,
    })

    host.observe(function(id: ReceiptTypes.Id): ReceiptTypes.Cleanup?
        local state = states[id]
        return function()
            if states[id] == state then
                states[id] = nil
            end
        end
    end)

    local function handleWith(productId: number, grant: ReceiptTypes.Grant)
        if grants[productId] ~= nil then
            error(`receipts: the product {productId} already has a handler`, 2)
        end
        grants[productId] = grant
    end

    local function handle<A, R>(
        productId: number,
        operation: ReceiptTypes.Operation<A, R>,
        argsOf: (receipt: ReceiptTypes.ReceiptInfo) -> A
    )
        handleWith(productId, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            return host.apply(receipt.PlayerId, operation, argsOf(receipt)).ok
        end)
    end

    return {
        handle = handle,
        -- TODO(inbox): a purchase for someone else, or outside the profile, is a transfer whose
        -- debit is empty (design 11.2, 11.3). The inbox module gives the grant to pass here: it
        -- puts the outbox entry in the buyer's memory, so the entry and the receipt leave in the
        -- same write, and the delivery then follows T3.
        handleWith = handleWith,
        process = function(receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Answer
            return processReceipt(context, receipt)
        end,
    }
end

return createReceipts
