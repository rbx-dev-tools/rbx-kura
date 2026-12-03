-- The receipts module (design 11.2, requirement T5): a plug-in of the core that keeps the
-- purchase ids of a record in its zone `receipts`, and the function a game gives to
-- ProcessReceipt. Create it before any record is loaded.
--
--   local receipts = createReceipts(store)
--   receipts.handle(COINS_PRODUCT, grantCoins, function(receipt) return { amount = 500 } end)
--   MarketplaceService.ProcessReceipt = function(receipt)
--       return if receipts.processAsync(receipt) == "PurchaseGranted"
--           then Enum.ProductPurchaseDecision.PurchaseGranted
--           else Enum.ProductPurchaseDecision.NotProcessedYet
--   end
--
-- or, with the per-product handlers of the platform (requirement T5, section 0), the same handling
-- over the same received ids, so a game that moves from one to the other grants nothing twice:
--
--   MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receipt)
--       return if receipts.processBoundAsync(receipt) == "Processed"
--           then Enum.ReceiptDecision.Processed
--           else Enum.ReceiptDecision.NotProcessedYet
--   end, receipts.products())
--
-- A server has ONE ProcessReceipt: a second assignment replaces the first. A game with two stores,
-- each with its receipts module, assigns it once, with a function that hands each receipt to the
-- module whose `products()` holds its product (docs/modules/receipts.md, "Two stores on one
-- server"):
--
--   MarketplaceService.ProcessReceipt = function(receipt)
--       local receipts = if table.find(petReceipts.products(), receipt.ProductId)
--           then petReceipts
--           else playerReceipts
--       return if receipts.processAsync(receipt) == "PurchaseGranted" then ... else ...
--   end
--
-- A receipt handed to a module that has no handler for it, while another module of the server
-- has one, answers NotProcessedYet with a warning naming both stores (`warnMisrouted`).
--
-- The purchase id and the grant go in the same write, and the answer is PurchaseGranted only
-- after that write is `Saved`: the pattern is ProfileStore's (MadStudio), made safe by an awaited
-- save as in Scribe (ericplane).
-- A grant is never refused by an `allow` hook: a purchase is mandatory.
local Kura = require("./roblox_packages/Kura")
local ReceiptFormat = require("./ReceiptFormat")
local ReceiptTypes = require("./ReceiptTypes")
local answerReceipt = require("./answerReceipt")
local decisionOf = require("./decisionOf")
local mergeReceipts = require("./mergeReceipts")
local serverReceipts = require("./serverReceipts")
local readNumbers = Kura.internal.readNumbers

type Session = Kura.Session

local function createReceipts(store: Kura.Store, config: ReceiptTypes.Config?): ReceiptTypes.Receipts
    local host = Kura.internal.hostOf(store)
    local kept = (config and config.kept) or ReceiptFormat.RECEIPTS_KEPT
    local states: { [string]: ReceiptTypes.SessionState } = {}
    local grants: { [number]: ReceiptTypes.Grant } = {}
    local retrySaves = (config and config.retrySaves) or 0
    if retrySaves < 0 or retrySaves % 1 ~= 0 then
        error(`receipts: retrySaves must be a whole number that is not negative, got {retrySaves}`, 2)
    end
    local context: ReceiptTypes.Context =
        { host = host, store = store, states = states, grants = grants, kept = kept, retrySaves = retrySaves }
    -- Known to the other receipts modules of the server, for the warning of a receipt routed to the
    -- wrong one (`warnMisrouted`).
    local window = host.services.writes
    if window ~= nil then
        if serverReceipts[window] == nil then
            serverReceipts[window] = {}
            setmetatable(serverReceipts[window], { __mode = "v" })
        end
        table.insert(serverReceipts[window], context)
    end

    host.register({
        name = ReceiptFormat.PLUGIN_NAME,
        zones = { ReceiptFormat.ZONE },
        -- The union of the stored receipts and of the snapshot's, trimmed to the most recent: a
        -- write never removes a receipt the key holds.
        merge = function(_: string, stored: unknown, memory: unknown, _: Kura.SaveContext): unknown
            return mergeReceipts(stored, memory, kept)
        end,
        -- A saved write holds what its transform saw and what its snapshot carried.
        afterSave = function(
            session: Session,
            outcome: Kura.SaveOutcome,
            seen: { [string]: unknown },
            save: Kura.SaveContext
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
            for purchaseId, order in readNumbers(seen[ReceiptFormat.ZONE]) do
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

    -- The binding in force for each product, a table of its own per call, so the cleanup of a
    -- binding that was replaced since removes nothing (design 31.5).
    local bindings: { [number]: {} } = {}

    local function handleWith(productId: number, grant: ReceiptTypes.Grant): () -> ()
        if grants[productId] ~= nil then
            -- A game that reads its product ids from place attributes binds again when they change.
            host.services.report.warn(`receipts: the product {productId} had a handler, which this one replaces`)
        end
        local binding = {}
        bindings[productId] = binding
        grants[productId] = grant
        return function()
            if bindings[productId] == binding then
                bindings[productId] = nil
                grants[productId] = nil
            end
        end
    end

    local function handle<A, R>(
        productId: number,
        operation: Kura.Operation<A, R>,
        argsOf: (receipt: ReceiptTypes.ReceiptInfo) -> A
    ): () -> ()
        return handleWith(productId, function(receipt: ReceiptTypes.ReceiptInfo): boolean
            return store.apply(receipt.PlayerId, operation, argsOf(receipt)).ok
        end)
    end

    return {
        handle = handle,
        -- A purchase for someone else, or outside the profile, is a transfer whose debit is empty
        -- (design 11.2, 11.3): the grant given here calls `inbox.send`, which puts the outbox
        -- entry in the buyer's memory and asks a save at once. That save waits until the purchase
        -- id is in memory too (`host.within` holds every snapshot until the grant is settled), so
        -- the entry and the purchase id leave in the same write, and the delivery follows T3. An
        -- entry is a change of memory: a grant that sends and then fails keeps its purchase id.
        -- The grant changes records of this store only: another instance refuses a change made
        -- inside it (the core's `refuseForeignChange`), since no write could carry that change with
        -- the purchase id, and a crash between two saves would lose the purchase or grant it twice.
        handleWith = handleWith,
        processAsync = function(receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Answer
            return answerReceipt(context, receipt)
        end,
        processBoundAsync = function(receipt: ReceiptTypes.ReceiptInfo): ReceiptTypes.Decision
            return decisionOf(answerReceipt(context, receipt))
        end,
        products = function(): { number }
            local list: { number } = {}
            for productId in grants do
                table.insert(list, productId)
            end
            table.sort(list)
            return list
        end,
    }
end

return createReceipts
