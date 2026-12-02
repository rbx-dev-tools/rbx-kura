-- Audit and switches page: the sink that logs economy events to AnalyticsService.
local PlayerData = require("../../../../src")

return function(playerData: PlayerData.PlayerData)
    --- page
    -- Logs to AnalyticsService.
    local sink = PlayerData.createAnalyticsSink(playerData, {
        currencies = { coins = "Coins" }, -- total name -> currency name; others are not logged
    })
    --- end
    return sink -- give it to `createAudit` in place of the collector
end
