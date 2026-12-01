-- Audit and switches page: the sink that logs economy events to AnalyticsService.
local PlayerData = require("../../../../src")

-- `game` and `Enum` are `any` here: the standard platform the analysis runs on knows no Roblox
-- global.
return function(services: PlayerData.Services, game: any, Enum: any)
    --- page
    local Players = game:GetService("Players")
    local AnalyticsService = game:GetService("AnalyticsService")
    local sink = PlayerData.createAnalyticsSink({
        logEconomyEvent = function(userId, flow, currency, amount, endingBalance, transactionType, itemSku)
            local player = Players:GetPlayerByUserId(userId)
            if player ~= nil then
                local flowType = Enum.AnalyticsEconomyFlowType[flow]
                AnalyticsService:LogEconomyEvent(
                    player,
                    flowType,
                    currency,
                    amount,
                    endingBalance,
                    transactionType,
                    itemSku
                )
            end
        end,
    }, {
        currencies = { coins = "Coins" }, -- total name -> currency name; others are not logged
        warn = services.report.warn,
        count = services.report.count,
    })
    --- end
    return sink -- give it to `createAudit` in place of the collector
end
