-- The lease a taker counts with for a holder it observed (design 7.5, requirement P3): the longer
-- of its own and the one the holder wrote in the record (`owner.lease`), which a holder with a
-- longer renewal period does. Servers of two periods, during an update, never take from each other
-- early, and a load waits for such a holder as long as it needs. A stored lease counts up to
-- `LEASE_MAX_SECONDS`, so a corrupt field cannot hold a record for ever.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")

local function observedLease(own: number, holder: SessionTypes.Holder?): number
    local stored = if holder ~= nil then holder.lease or 0 else 0
    return math.max(own, math.min(stored, SessionFormat.LEASE_MAX_SECONDS))
end

return observedLease
