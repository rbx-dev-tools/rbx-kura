-- An announced restart of this server (requirement E8): `ServerRestartScheduled` gave the earliest
-- time it may happen, `restartAt`, in seconds since the Unix epoch.
--
--   1. Every held record is saved at once, each through its lane: whatever happens next, the most
--      a player loses is what they did since the announcement.
--   2. `RESTART_SAVE_LEAD_SECONDS` before the announced time, every held record is saved again.
--
-- Nothing is closed and nothing is released: a restart may come well after the time announced
-- (requirements, section 0), and a server closed early would leave the players who stayed with
-- nothing saved for all that time. The sessions go on, with their periodic saves, and the real
-- shutdown is handled as any other, by BindToClose (`closeSessions`).
--
-- A restart announced with less notice than the lead is saved once, at the announcement. A later
-- announcement of another time replaces the timer of an earlier one; one of the same time again
-- changes nothing.
--
-- The time left is read on the wall clock of this server, the only clock that shares its origin
-- with the announced time. It is no safety rule: a clock that is off moves the second save, and
-- the periodic saves and BindToClose do not depend on it.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local saveHeldSessions = require("./saveHeldSessions")

local function restartSessions(context: SessionTypes.Context, restartAt: number)
    if context.closing then
        return
    end
    local services = context.services
    services.report.count("restart.announced", 1)
    if context.restartAt == restartAt then
        -- The same announcement again: its saves are done or armed, and each would cost a write
        -- per player outside the budget.
        services.report.count("restart.repeated", 1)
        return
    end
    context.restartAt = restartAt
    saveHeldSessions(context)

    local cancel = context.cancelRestart
    if cancel ~= nil then
        context.cancelRestart = nil
        cancel()
    end
    local left = restartAt - services.clocks.time() - SessionFormat.RESTART_SAVE_LEAD_SECONDS
    if left <= 0 then
        return
    end
    context.cancelRestart = services.tasks.delay(left, function()
        context.cancelRestart = nil
        if not context.closing then
            services.report.count("restart.saved", 1)
            saveHeldSessions(context)
        end
    end)
end

return restartSessions
