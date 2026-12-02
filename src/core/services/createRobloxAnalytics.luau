-- The analytics port of the services over Roblox's `AnalyticsService` (design 11.5), which the
-- default sink of the audit logs to: an economy event for a player of this server, nothing for one
-- who left. `createRobloxServices` builds it over the engine.
--
-- All three are `any` here for the reason `createRobloxServices` gives: this repository is
-- analysed on the standard platform, which knows no Roblox type.
local ServiceTypes = require("./ServiceTypes")

local function createRobloxAnalytics(
    analyticsService: any, -- AnalyticsService: the standard platform has no Roblox type
    playersService: any, -- Players: likewise
    flowTypes: any -- Enum.AnalyticsEconomyFlowType: likewise
): ServiceTypes.Analytics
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
