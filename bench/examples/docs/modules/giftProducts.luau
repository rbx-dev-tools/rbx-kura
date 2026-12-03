-- Receipts page: a developer product one player buys for another (A33).
local Gifts = require("../../../../modules/gifts")
local Inbox = require("../../../../modules/inbox")
local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")

-- `prompt` is `MarketplaceService:PromptProductPurchase` in a game: the analysis knows no
-- Roblox global.
return function(store: Kura.Store, receipts: Receipts.Receipts, prompt: (userId: number, productId: number) -> ())
    --- page
    type Gems = { count: number }
    -- `prompt(userId, productId)` opens `MarketplaceService:PromptProductPurchase` for that player.
    local GEMS_GIFT = 1234567890 -- a developer product of your game

    local inbox = Inbox.create(store)
    local gifts = Gifts.create(store, receipts, inbox)
    local gems = store.slice<<Gems>>({ key = "gems", default = { count = 0 } })
    -- The giver paid Robux: the debit moves nothing.
    local give = gems.operation({
        name = "Gems.give",
        run = function(data, _gift: { amount: number })
            return data, nil
        end,
    })
    local receive = gems.operation({
        name = "Gems.receive",
        run = function(data, gift: { amount: number })
            data.count += gift.amount
            return data, nil
        end,
    })
    local gemsGift = inbox.transfer({ name = "Gems.gift", debit = give, credit = receive })
    gifts.product(GEMS_GIFT, gemsGift, function(_receipt, _receiverId)
        return { amount = 100 }
    end)

    -- On the giver's request, from a RemoteEvent: the receiver is saved, then the prompt opens.
    local function promptGift(giverId: number, receiverId: number): Kura.Result<nil>
        local ready = gifts.prepareAsync(giverId, receiverId, GEMS_GIFT)
        if ready.ok then
            prompt(giverId, GEMS_GIFT)
        end
        return ready
    end
    --- end
    return { gifts = gifts, gems = gems, promptGift = promptGift }
end
