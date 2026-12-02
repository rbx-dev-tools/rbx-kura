-- The gifts module (design 32.6, requirement A33): a developer product one player buys for
-- another. The giver chooses the receiver before the purchase prompt, and the choice is saved in
-- the giver's record; the receipt then sends the gift through the inbox. Create it before any
-- record is loaded, over the receipts and the transfers modules of the same instance.
--
--   local gifts = PlayerData.createGifts(playerData, receipts, inbox)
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
local InboxTypes = require("../inbox/InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptTypes = require("../receipts/ReceiptTypes")
local grantGift = require("./grantGift")
local prepareGift = require("./prepareGift")
local readIntents = require("./readIntents")

local function createGifts(
    playerData: PlayerDataTypes.PlayerData,
    receipts: ReceiptTypes.Receipts,
    inbox: InboxTypes.Inbox
): GiftTypes.Gifts
    local host = playerData.host
    local context: GiftTypes.Context = { host = host, playerData = playerData, inbox = inbox, products = {} }

    host.register({
        name = GiftFormat.PLUGIN_NAME,
        zones = { GiftFormat.ZONE },
        -- Only the session that holds the record writes its intents (P1): memory is the zone.
        merge = function(_: string, _stored: unknown, memory: unknown, _: PlayerDataTypes.SaveContext): unknown
            return memory
        end,
    })

    return {
        product = function(
            productId: number,
            transfer: InboxTypes.Transfer,
            argsOf: (receipt: ReceiptTypes.ReceiptInfo, receiverId: PlayerDataTypes.Id) -> unknown
        ): () -> ()
            local product: GiftTypes.GiftProduct = { transfer = transfer, argsOf = argsOf }
            context.products[productId] = product
            local unbind = receipts.handleWith(productId, function(receipt: ReceiptTypes.ReceiptInfo): boolean
                return grantGift(context, product, receipt)
            end)
            return function()
                if context.products[productId] == product then
                    context.products[productId] = nil
                end
                unbind()
            end
        end,
        prepareAsync = function(
            giverId: PlayerDataTypes.Id,
            receiverId: PlayerDataTypes.Id,
            productId: number
        ): PlayerDataTypes.Result<nil>
            return prepareGift(context, giverId, receiverId, productId)
        end,
        intended = function(giverId: PlayerDataTypes.Id, productId: number): PlayerDataTypes.Id?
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
