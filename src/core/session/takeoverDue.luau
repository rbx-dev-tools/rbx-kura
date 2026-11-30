-- Whether a holder stayed still long enough to be taken over (design 7.5, requirement P3): the
-- whole lease plus a margin, on the taker's own clocks, since the instant its observation
-- returned. The duration is the smaller of two local measures, so no clock can make the wait
-- shorter, and no date of another server is read. The takeover itself stays conditional on the
-- stored owner being exactly the one observed.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")

local function takeoverDue(observation: SessionTypes.Observation, clocks: LibraryTypes.Clocks): boolean
    local _, waited = elapsedSince(observation.since, clocks)
    return waited >= SessionFormat.LEASE_SECONDS + SessionFormat.TAKEOVER_MARGIN_SECONDS
end

return takeoverDue
