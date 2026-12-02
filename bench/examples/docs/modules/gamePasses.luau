-- Game passes page: a pass with a permanent good, and a pass whose bonus a trial unlocks.
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

--- page
type Armory = { swords: { string } }

local VIP_PASS_ID = 1234567
local DOUBLE_COINS_PASS_ID = 7654321

-- `check` asks the platform: on a server, `MarketplaceService:GetPassOwnershipAsync(player, passId)`
-- with `{ owned = ownership.Owned, active = ownership.Active }`.
return function(
    playerData: PlayerData.PlayerData,
    armory: PlayerData.Slice<Armory>,
    check: (userId: number, passId: number) -> PlayerData.PassOwnership
)
    local passes = PlayerData.createGamePasses(playerData, {
        passes = { vip = VIP_PASS_ID, doubleCoins = DOUBLE_COINS_PASS_ID },
        check = check,
    })

    -- The permanent good of a pass: granted once per record, and only when the pass is bought.
    local giveSword = armory.operation({
        name = "Armory.giveSword",
        category = "Pass",
        run = function(data, sword: string)
            local swords = table.clone(data.swords)
            table.insert(swords, sword)
            return { swords = swords }, nil
        end,
    })
    passes.onOwned("vip", giveSword, function(_: number): string
        return "vip-sword"
    end)

    -- A purchase, or the start of a trial: PromptGamePassPurchaseFinished fires for both.
    local function purchaseFinished(userId: number, done: boolean)
        if done then
            passes.refresh(userId)
        end
    end

    -- What a pass unlocks while it is active, trial included: read it, never store it.
    local function coinsFor(userId: number, amount: number): number
        return if passes.active(userId, "doubleCoins") then amount * 2 else amount
    end

    return { passes = passes, purchaseFinished = purchaseFinished, coinsFor = coinsFor }
end
