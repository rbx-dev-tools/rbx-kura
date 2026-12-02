-- The zones a record has once write 1 acquired it (requirement A31, design 32.2), and its count of
-- sessions. A player's load counts one more; a tool's quiet load counts nothing. A record with no
-- readable clock starts from `epoch`, the acquisitions it had before (tools' included), so a record
-- played before the zone existed is never taken for a new one. The other fields of the zone, a
-- newer build's, are kept. Pure: write 1 runs it at each run.
local RecordFormat = require("./RecordFormat")
local asTable = require("../../libraries/asTable")
local readClock = require("./readClock")

local function countSession(
    zones: { [string]: unknown },
    epoch: number,
    counted: boolean
): ({ [string]: unknown }, number)
    local clock = readClock(zones)
    local sessions = (if clock ~= nil then clock.sessions else epoch) + (if counted then 1 else 0)
    local stamped: { [unknown]: unknown } = table.clone(asTable(zones[RecordFormat.CLOCK_ZONE]) or {})
    stamped.sessions = sessions
    local next = table.clone(zones)
    next[RecordFormat.CLOCK_ZONE] = stamped
    return next, sessions
end

return countSession
