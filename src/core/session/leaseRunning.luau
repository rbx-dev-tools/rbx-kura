-- Whether the time of the local lease still runs (design 7.3, requirement P2): the last save that
-- spoke was saved, and the lease, counted from a time read before that save was sent, has more
-- than its margin left. The part of `leaseConfirmed` that does not ask whether the session is held
-- or the server closing: what the decided steps of a transaction ask (`applySteps`), since a
-- release is the last write that can carry them.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")

local function leaseRunning(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    if context.mode == "unlocked" then
        -- No owner, no lease: two servers may hold the record at once, so value never leaves (C3).
        return false
    end
    local leaseStart = session.leaseStart
    if session.lastOutcome ~= "Saved" or leaseStart == nil then
        return false
    end
    local elapsed = elapsedSince(leaseStart, context.services.clocks)
    return elapsed < SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS
end

return leaseRunning
