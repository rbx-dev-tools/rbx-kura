-- The durations of the session protocol that follow from the renewal period of an instance (the
-- option `renewSeconds`, requirements E3, E10, P2, P3): the lease is `LEASE_PERIODS` periods, so
-- two renewals may fail before the holder stops letting value out; a periodic save waits for the
-- request budget at most `STRETCH_PERIODS` periods after the last one; the second save before an
-- announced restart comes one period ahead of it (E8); a release waits for a reserved slice at
-- most one period, so its write still lands within the lease its last renewal began (design 7.2);
-- and a load waits for a holder's lease, the margin of a takeover and the 30 s of BindToClose
-- before it gives up.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")

local function sessionTimes(renewSeconds: number): SessionTypes.Times
    local lease = renewSeconds * SessionFormat.LEASE_PERIODS
    return {
        renew = renewSeconds,
        lease = lease,
        stretch = renewSeconds * SessionFormat.STRETCH_PERIODS,
        restartLead = renewSeconds,
        reservedWait = renewSeconds,
        loadTimeout = lease + SessionFormat.LOAD_TIMEOUT_BEYOND_LEASE_SECONDS,
    }
end

return sessionTimes
