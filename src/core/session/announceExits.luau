-- Tells the game when the answer of `exitsOpen` changes (requirement A9), so an interface greys
-- a shop out instead of failing a click. The answer itself is always computed at the call; this
-- only announces it: after every save and every change of state, and by one timer set for the
-- instant the lease runs out of margin. What a plug-in closes (a switch) is announced with the next
-- of those: at most one save period late.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")
local exitRefusal = require("./exitRefusal")
local logStep = require("../report/logStep")

local announceExits: (context: SessionTypes.Context, session: SessionTypes.Session) -> ()

function announceExits(context: SessionTypes.Context, session: SessionTypes.Session)
    local cancel = session.cancelExitsTimer
    if cancel ~= nil then
        session.cancelExitsTimer = nil
        cancel()
    end
    local open = session.state == "Held" and exitRefusal(context, session, nil) == nil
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
        logStep(context, "freeze", session, { outcome = if open then "Open" else "Frozen" })
        context.signals.exitsChanged.fire(session.id, open)
    end
end

return announceExits
