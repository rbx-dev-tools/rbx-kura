-- Raises the sequence numbers of a zone in memory (`sent`, `applied`) to those a committed write
-- or the load saw in the key, where the key is ahead, and the floor of the zone the same way. It
-- never is in the ordinary run; after a restore or a tool it can be, and a number that went down
-- would let an entry apply twice. A partner at or below the floor in memory was forgotten here
-- (design 11.3, "Bounded memory"), and an older write still names it: it stays forgotten.
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local readCounters = require("./readCounters")
local readFloor = require("./readFloor")

local function raiseCounters(
    state: InboxTypes.State,
    session: KuraTypes.Session,
    zone: string,
    floorZone: string,
    seen: { [string]: unknown }
)
    local host = state.host
    local floor = readFloor(host.zone(session, floorZone))
    local seenFloor = readFloor(seen[floorZone])
    if seenFloor > floor then
        floor = seenFloor
        host.setZone(session, floorZone, floor)
    end
    local memory = readCounters(host.zone(session, zone))
    local raised = false
    for partner, seq in readCounters(seen[zone]) do
        if seq > (memory[partner] or 0) and (memory[partner] ~= nil or seq > floor) then
            memory[partner] = seq
            raised = true
        end
    end
    if raised then
        host.setZone(session, zone, memory)
    end
end

return raiseCounters
