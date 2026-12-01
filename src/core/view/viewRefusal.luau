-- Why a view must not send its read now (requirement A17, design 29.1), or nil when it may. Asked
-- before anything is sent, so a refused view costs no request:
--
--   "Closing"   the server is shutting down: its requests are for the releases
--   "Limited"   a throttle code paused the views; or they sent `viewReadsPerMinute` reads in the
--               last minute; or the server has fewer than `BUDGET_FLOOR` `GetAsync` requests left,
--               which the polls of a waiting load need (design 7.5)
--
-- A view refused for the budget gives way to the loads, and never the reverse.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local ViewFormat = require("./ViewFormat")
local ViewTypes = require("./ViewTypes")

local function viewRefusal(context: SessionTypes.Context, views: ViewTypes.Views): PlayerDataTypes.Reason?
    if context.closing then
        return "Closing"
    end
    local services = context.services
    local now = services.clocks.clock()
    local reads = views.reads
    while reads[1] ~= nil and reads[1] <= now - ViewFormat.WINDOW_SECONDS do
        table.remove(reads, 1)
    end
    local port = services.budget
    if
        now < views.pausedUntil
        or #reads >= context.settings.viewReadsPerMinute
        or (port ~= nil and port.available("GetAsync") - 1 < ViewFormat.BUDGET_FLOOR)
    then
        services.report.count("view.limited", 1)
        return "Limited"
    end
    return nil
end

return viewRefusal
