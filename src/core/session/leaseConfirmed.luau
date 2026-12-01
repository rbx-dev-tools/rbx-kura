-- The local lease, the whole rule (design 7.3, requirement P2): whether value may leave this
-- record now, by the core's rule alone. Computed from the clocks at the call, by the code that is
-- about to let value out: no timer takes that answer back, so a server that wakes from a pause
-- cannot move value in whatever order its threads resume.
--
-- The lease is confirmed while the session is held (not releasing), the server is not closing,
-- the last save that spoke was saved, and the lease, counted from a time read before that save was
-- sent, has more than its margin left. The duration is the larger of two local measures.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")

local function leaseConfirmed(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    if context.mode == "unlocked" then
        -- No owner, no lease: two servers may hold the record at once, so value never leaves (C3).
        return false
    end
    local leaseStart = session.leaseStart
    if session.state ~= "Held" or context.closing or session.lastOutcome ~= "Saved" or leaseStart == nil then
        return false
    end
    local elapsed = elapsedSince(leaseStart, context.services.clocks)
    return elapsed < SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS
end

return leaseConfirmed
