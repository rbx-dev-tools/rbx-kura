-- Tells the game when the answer of `exitsOpen` changes (requirement A9), so an interface greys
-- a shop out instead of failing a click. The answer itself is always computed at the call; this
-- only announces it: after every save and every change of state, and by one timer set for the
-- instant the lease runs out of margin.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")
local exitsOpen = require("./exitsOpen")

local announceExits: (context: SessionTypes.Context, session: SessionTypes.Session) -> ()

function announceExits(context: SessionTypes.Context, session: SessionTypes.Session)
    local cancel = session.cancelExitsTimer
    if cancel ~= nil then
        session.cancelExitsTimer = nil
        cancel()
    end
    local open = exitsOpen(context, session)
    local leaseStart = session.leaseStart
    if open and leaseStart ~= nil then
        local elapsed = elapsedSince(leaseStart, context.services.clocks)
        local left = SessionFormat.LEASE_SECONDS - SessionFormat.EXIT_MARGIN_SECONDS - elapsed
        session.cancelExitsTimer = context.services.tasks.delay(math.max(left, 0), function()
            session.cancelExitsTimer = nil
            announceExits(context, session)
        end)
    end
    if open ~= session.exitsAnnounced then
        session.exitsAnnounced = open
        context.signals.exitsChanged.fire(session.id, open)
    end
end

return announceExits
