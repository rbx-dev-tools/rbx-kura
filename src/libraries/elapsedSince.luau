-- The duration since `start`, measured twice on this server: by the difference of `os.clock` and
-- by the difference of `os.time`. Returns the larger, then the smaller.
--
-- A holder takes the larger for its lease: if one clock stopped while the server was frozen, the
-- other still shows the gap, and a wall clock that jumped forward only ends the lease early. A
-- taker takes the smaller for its wait, so no clock can make it shorter. Both are durations on
-- one machine: no date ever crosses to another server (design 7.3, 7.5).
local LibraryTypes = require("./LibraryTypes")

local function elapsedSince(start: LibraryTypes.Stamp, clocks: LibraryTypes.Clocks): (number, number)
    local byClock = clocks.clock() - start.clock
    local byTime = clocks.time() - start.time
    return math.max(byClock, byTime), math.min(byClock, byTime)
end

return elapsedSince
