-- The default sink of the audit (design 11.5): it logs every event as economy events of
-- AnalyticsService, which is enough for a modest game. A large economy gives the audit a sink
-- that posts the batches to its own collector, where the checks of I3 run.
--
-- A call that raises is counted and the batch goes on: the sink never raises, so the audit never
-- counts one of its batches as lost for one bad event.
local AuditFormat = require("./AuditFormat")
local AuditTypes = require("./AuditTypes")
local Kura = require("./roblox_packages/Kura")
local createRobloxAnalytics = require("./createRobloxAnalytics")
local mapEconomyEvents = require("./mapEconomyEvents")

local function createAnalyticsSink(store: Kura.Store, config: AuditTypes.AnalyticsConfig?): AuditTypes.Sink
    local settings: AuditTypes.AnalyticsConfig = config or {}
    local services = Kura.internal.hostOf(store).services
    local given = settings.analytics
    if given == nil then
        local engine = Kura.internal.findRobloxEngine()
        if engine == nil then
            error(AuditFormat.NO_ANALYTICS, 0)
        end
        local game = engine.game
        given = createRobloxAnalytics(
            game:GetService("AnalyticsService"),
            game:GetService("Players"),
            engine.Enum.AnalyticsEconomyFlowType
        )
    end
    assert(given ~= nil, "an analytics port, given or built")
    local analytics: AuditTypes.Analytics = given
    local count, warn = services.report.count, services.report.warn
    local warned = false

    local function log(call: AuditTypes.EconomyCall)
        analytics.logEconomyEvent(
            call.userId,
            call.flow,
            call.currency,
            call.amount,
            call.endingBalance,
            call.transactionType,
            call.itemSku
        )
    end

    return {
        send = function(batch: AuditTypes.Batch)
            for _, event in batch.events do
                local mapped, calls, skipped = pcall(mapEconomyEvents, event, settings)
                if not mapped then
                    count(AuditFormat.COUNT_ANALYTICS_FAILED, 1)
                    continue
                end
                if skipped > 0 then
                    count(AuditFormat.COUNT_ANALYTICS_SKIPPED, skipped)
                    if not warned then
                        warned = true
                        warn("audit: an event carries no balance, so nothing is logged for it: give `balancesOf`")
                    end
                end
                for _, call in calls do
                    if not pcall(log, call) then
                        count(AuditFormat.COUNT_ANALYTICS_FAILED, 1)
                    end
                end
            end
        end,
    }
end

return createAnalyticsSink
