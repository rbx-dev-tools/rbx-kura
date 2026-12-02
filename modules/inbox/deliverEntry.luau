-- Takes one durable outbox entry to its target (design 11.3, step 3) and says whether it is
-- confirmed delivered. May yield. The caller gives the lowest entry of a pair, and the next one
-- only once this one answered "Delivered": sent ahead, an entry moves `applied` past the earlier
-- one, which is then refused as already applied, its value lost.
--
-- Local delivery: when this server holds the target, the credit goes to its memory directly, and
-- the entry is confirmed by the target's next saved write. Only when the target's memory is
-- exactly one entry behind, at the entry the pair sent before this one (`after`): if it is further
-- behind, an earlier entry sits in the key's inbox where the target has not read it yet, and a
-- credit given in memory ahead of it would skip it. The entry then goes to the key like any other.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local applyDelivery = require("./applyDelivery")
local deposit = require("./deposit")
local readCounters = require("./readCounters")

type Answer = InboxTypes.DeliveryAnswer

local function deliverEntry(state: InboxTypes.State, entry: InboxTypes.Delivery): Answer
    local host = state.host
    local target = host.sessionOf(entry.to)
    if target ~= nil then
        local inMemory = readCounters(host.zone(target, InboxFormat.ZONE_APPLIED))[entry.from] or 0
        local after = if entry.after ~= nil then entry.after else entry.seq - 1
        if inMemory == after then
            if applyDelivery(state, target, entry) == "Later" then
                return "Later"
            end
            inMemory = entry.seq
        end
        if inMemory >= entry.seq then
            local saved = state.savedApplied[target.sessionId]
            if saved ~= nil and (saved[entry.from] or 0) >= entry.seq then
                return "Delivered"
            end
            return "Later"
        end
    end
    local place = host.locate(entry.to)
    if place == nil then
        return "Erased"
    end
    return deposit(host.services, place, entry, state.limits)
end

return deliverEntry
