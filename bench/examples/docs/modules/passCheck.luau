-- Game passes page: the smallest use, one VIP pass checked with GetPassOwnershipAsync.
local GamePasses = require("../../../../modules/gamePasses") -- shown: local GamePasses = require(game:GetService("ServerStorage").Packages.GamePasses)
local Kura = require("../../../../src")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(store: Kura.Store, game: any)
    --- page
    local Players = game:GetService("Players")
    local MarketplaceService = game:GetService("MarketplaceService")

    local VIP_PASS = 1234567 -- the id of your game pass

    -- Before any player is loaded.
    local passes = GamePasses.create(store, {
        passes = { vip = VIP_PASS },
        -- Asks Roblox whether the player bought the pass (Owned) or may use it now, bought or in a
        -- free trial (Active).
        check = function(userId, passId)
            local player = Players:GetPlayerByUserId(userId)
            local ownership = MarketplaceService:GetPassOwnershipAsync(player, passId)
            return { owned = ownership.Owned, active = ownership.Active }
        end,
    })

    -- Anywhere in the game, never yields: true while the player bought the pass or is trying it.
    local function isVip(userId: number): boolean
        return passes.active(userId, "vip")
    end
    --- end

    return { passes = passes, isVip = isVip }
end
