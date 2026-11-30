-- Raises the sequence numbers of a zone in memory (`sent`, `applied`) to those a committed write
-- or the load saw in the key, where the key is ahead. It never is in the ordinary run; after a
-- restore or a tool it can be, and a number that went down would let an entry apply twice.
local InboxTypes = require("./InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local readCounters = require("./readCounters")

local function raiseCounters(state: InboxTypes.State, session: PlayerDataTypes.Session, zone: string, seen: unknown)
    local memory = readCounters(state.host.zone(session, zone))
    local raised = false
    for partner, seq in readCounters(seen) do
        if seq > (memory[partner] or 0) then
            memory[partner] = seq
            raised = true
        end
    end
    if raised then
        state.host.setZone(session, zone, memory)
    end
end

return raiseCounters
