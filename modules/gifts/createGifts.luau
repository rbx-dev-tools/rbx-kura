-- The gifts module (design 32.6, requirement A33): a developer product one player buys for
-- another. The giver chooses the receiver before the purchase prompt, and the choice is saved in
-- the giver's record; the receipt then sends the gift through the inbox. Create it before any
-- record is loaded, over the receipts and the transfers modules of the same instance.
--
--   local gifts = Gifts.create(store, receipts, inbox)
--   gifts.product(GEMS_GIFT, gemsGift, function(_receipt, _receiverId) return { amount = 100 } end)
--   -- on the giver's request:
--   if gifts.prepareAsync(giver.UserId, receiverId, GEMS_GIFT).ok then
--       MarketplaceService:PromptProductPurchase(giver, GEMS_GIFT)
--   end
--
-- The receipt is granted once (T5: the purchase id leaves with the outbox entry), and the
-- receiver is credited once, online here, on another server or offline (T1, T3).
local GiftFormat = require("./GiftFormat")
local GiftTypes = require("./GiftTypes")
local Inbox = require("./roblox_packages/Inbox")
local Kura = require("./roblox_packages/Kura")
local Receipts = require("./roblox_packages/Receipts")
local grantGift = require("./grantGift")
local prepareGift = require("./prepareGift")
local readIntents = require("./readIntents")

local function createGifts(store: Kura.Store, receipts: Receipts.Receipts, inbox: Inbox.Inbox): GiftTypes.Gifts
    local host = Kura.internal.hostOf(store)
    local context: GiftTypes.Context = { host = host, store = store, inbox = inbox, products = {} }

    host.register({
        name = GiftFormat.PLUGIN_NAME,
        zones = { GiftFormat.ZONE },
        -- Only the session that holds the record writes its intents (P1): memory is the zone.
        merge = function(_: string, _stored: unknown, memory: unknown, _: Kura.SaveContext): unknown
            return memory
        end,
    })

    return {
        product = function(
            productId: number,
            transfer: Inbox.Transfer,
            argsOf: (receipt: Receipts.ReceiptInfo, receiverId: Kura.Id) -> unknown
        ): () -> ()
            local product: GiftTypes.GiftProduct = { transfer = transfer, argsOf = argsOf }
            context.products[productId] = product
            local unbind = receipts.handleWith(productId, function(receipt: Receipts.ReceiptInfo): boolean
                return grantGift(context, product, receipt)
            end)
            return function()
                if context.products[productId] == product then
                    context.products[productId] = nil
                end
                unbind()
            end
        end,
        prepareAsync = function(giverId: Kura.Id, receiverId: Kura.Id, productId: number): Kura.Result<nil>
            return prepareGift(context, giverId, receiverId, productId)
        end,
        intended = function(giverId: Kura.Id, productId: number): Kura.Id?
            local session = host.sessionOf(host.recordOf(giverId))
            if session == nil then
                return nil
            end
            local intent = readIntents(host.zone(session, GiftFormat.ZONE))[tostring(productId)]
            return if intent ~= nil then intent.to else nil
        end,
    }
end

return createGifts
