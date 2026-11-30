-- The local lease of the stand-in (design 7.3): held, the last save saved, and the lease counted
-- from before that save was sent has more than its margin left.
local StandinFormat = require("./StandinFormat")
local StandinTypes = require("./StandinTypes")

local function standinExitsOpen(context: StandinTypes.Context, memory: StandinTypes.Memory): boolean
    if memory.state ~= "Held" or memory.lastOutcome ~= "Saved" then
        return false
    end
    local elapsed = context.services.clocks.clock() - memory.leaseStart
    return elapsed < StandinFormat.LEASE_SECONDS - StandinFormat.EXIT_MARGIN_SECONDS
end

return standinExitsOpen
