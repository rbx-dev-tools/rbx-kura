-- How long the periodic save of a session can wait for the request budget (requirement E3, design
-- 23.4). It cannot (`urgent`) when it is a retry after a failure, the first save of a session that
-- has its lease to earn, or a save already stretched as far as the lease allows
-- (`RENEW_STRETCH_SECONDS` after the last one). Otherwise a save that carries changes goes before
-- one that only renews the lease. A slice with a `beforeSave` collector may change at the save
-- itself, so it counts as changed.
local BudgetTypes = require("../budget/BudgetTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")

local function saveClass(context: SessionTypes.Context, session: SessionTypes.Session): BudgetTypes.Class
    local due = session.due
    if session.failures > 0 or due.after <= 0 then
        return "urgent"
    elseif elapsedSince(due.from, context.services.clocks) >= SessionFormat.RENEW_STRETCH_SECONDS then
        return "urgent"
    end
    for _, at in session.changed do
        if at >= session.savedRevision then
            return "changed"
        end
    end
    for _, collectors in context.collectors do
        if #collectors > 0 then
            return "changed"
        end
    end
    return "renewal"
end

return saveClass
