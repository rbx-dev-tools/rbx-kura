-- AnalyticsService for the default sink of the audit (design 11.5): an economy event for a player
-- of this server, nothing for one who left. `createAnalyticsSink` builds it over the engine
-- (`Kura.internal.findRobloxEngine`) when the game gives no `analytics`.
--
-- All three are `any` here: this repository is analysed on the standard platform, which knows no
-- Roblox type.
local AuditTypes = require("./AuditTypes")

local function createRobloxAnalytics(
    analyticsService: any, -- AnalyticsService: the standard platform has no Roblox type
    playersService: any, -- Players: likewise
    flowTypes: any -- Enum.AnalyticsEconomyFlowType: likewise
): AuditTypes.Analytics
    return {
        logEconomyEvent = function(
            userId: number,
            flow: "Source" | "Sink",
            currency: string,
            amount: number,
            endingBalance: number,
            transactionType: string,
            itemSku: string?
        )
            local player = playersService:GetPlayerByUserId(userId)
            if player ~= nil then
                analyticsService:LogEconomyEvent(
                    player,
                    flowTypes[flow],
                    currency,
                    amount,
                    endingBalance,
                    transactionType,
                    itemSku
                )
            end
        end,
    }
end

return createRobloxAnalytics
