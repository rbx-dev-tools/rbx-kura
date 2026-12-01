-- The local lease, the whole rule (design 7.3, requirement P2): whether value may leave this
-- record now, by the core's rule alone. Computed from the clocks at the call, by the code that is
-- about to let value out: no timer takes that answer back, so a server that wakes from a pause
-- cannot move value in whatever order its threads resume.
--
-- The lease is confirmed while the session is held (not releasing), the server is not closing,
-- and its time still runs (`leaseRunning`): the last save that spoke was saved, and the lease,
-- counted from a time read before that save was sent, has more than its margin left. The
-- duration is the larger of two local measures.
local SessionTypes = require("./SessionTypes")
local leaseRunning = require("./leaseRunning")

local function leaseConfirmed(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    if session.state ~= "Held" or context.closing then
        return false
    end
    return leaseRunning(context, session)
end

return leaseConfirmed
