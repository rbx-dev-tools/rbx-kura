-- Tells the game when the answer of `canMoveValue` changes (requirement A9), so an interface greys
-- a shop out instead of failing a click. The answer itself is always computed at the call; this
-- only announces it: after every save and every change of state, and by one timer set for the
-- instant the lease runs out of margin. What a plug-in blocks (a switch) is announced with the next
-- of those: at most one save period late.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")
local logStep = require("../report/logStep")
local moveRefusal = require("./moveRefusal")

local announceCanMoveValue: (context: SessionTypes.Context, session: SessionTypes.Session) -> ()

function announceCanMoveValue(context: SessionTypes.Context, session: SessionTypes.Session)
    local cancel = session.cancelMoveTimer
    if cancel ~= nil then
        session.cancelMoveTimer = nil
        cancel()
    end
    local can = session.state == "Held" and moveRefusal(context, session, nil) == nil
    local leaseStart = session.leaseStart
    if can and leaseStart ~= nil then
        local elapsed = elapsedSince(leaseStart, context.services.clocks)
        local left = SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS - elapsed
        session.cancelMoveTimer = context.services.tasks.delay(math.max(left, 0), function()
            session.cancelMoveTimer = nil
            announceCanMoveValue(context, session)
        end)
    end
    if can ~= session.canMoveValueAnnounced then
        session.canMoveValueAnnounced = can
        logStep(context, "canMoveValue", session, { outcome = if can then "Yes" else "No" })
        context.signals.canMoveValueChanged.fire(session.id, can)
    end
end

return announceCanMoveValue
