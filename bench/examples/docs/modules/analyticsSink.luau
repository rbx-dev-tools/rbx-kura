-- Audit and switches page: the sink that logs economy events to AnalyticsService.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    -- Logs to AnalyticsService.
    local sink = Kura.createAnalyticsSink(store, {
        currencies = { coins = "Coins" }, -- total name -> currency name; others are not logged
    })
    --- end
    return sink -- give it to `createAudit` in place of the collector
end
