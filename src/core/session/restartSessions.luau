-- An announced restart of this server (requirement E8): `ServerRestartScheduled` gave the earliest
-- time it may happen, `restartAt`, in seconds since the Unix epoch.
--
--   1. Every held record is saved at once, each through its lane: whatever happens next, the most
--      a player loses is what they did since the announcement.
--   2. `RESTART_MARGIN_SECONDS` before the restart, the server closes its sessions as BindToClose
--      would (`closeSessions`): value frozen first, then every record saved and released in one
--      write, so the next server of each player finds it free and BindToClose has nothing left to
--      do. From there the server is closing for good: loads and changes are refused with
--      `Closing`, which is how the game learns that nothing more is saved here.
--
-- A restart announced with less notice than the margin closes at once. A later announcement
-- replaces the timer of an earlier one; once the sessions are closing, nothing reopens them.
--
-- The time left is read on the wall clock of this server, the only clock that shares its origin
-- with the announced time. It is no safety rule: a clock that is off moves the early close, and
-- BindToClose still releases whatever is held when the server really stops.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local closeSessions = require("./closeSessions")

local function restartSessions(context: SessionTypes.Context, restartAt: number)
    if context.closing then
        return
    end
    local services = context.services
    services.report.count("restart.announced", 1)
    local paths: { string } = {}
    for path in context.sessions do
        table.insert(paths, path)
    end
    table.sort(paths)
    for _, path in paths do
        local session = context.sessions[path]
        local lane = if session ~= nil then session.lane else nil
        if session ~= nil and lane ~= nil and session.state == "Held" then
            lane.ask("save")
        end
    end

    local cancel = context.cancelRestart
    if cancel ~= nil then
        cancel()
    end
    local left = restartAt - services.clocks.time() - SessionFormat.RESTART_MARGIN_SECONDS
    context.cancelRestart = services.tasks.delay(math.max(left, 0), function()
        context.cancelRestart = nil
        if not context.closing then
            services.report.count("restart.closed", 1)
            closeSessions(context)
        end
    end)
end

return restartSessions
