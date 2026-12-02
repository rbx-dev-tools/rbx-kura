-- Takes one durable outbox entry to its target (design 11.3, step 3) and says whether it is
-- confirmed delivered. May yield. The caller gives the lowest entry of a pair, and the next one
-- only once this one answered "Delivered": sent ahead, an entry moves `applied` past the earlier
-- one, which is then refused as already applied, its value lost.
--
-- Local delivery: when this server holds the target, the credit goes to its memory directly, and
-- the entry is confirmed by the target's next saved write. Only when the target's memory is
-- exactly one entry behind, at the entry the pair sent before this one (`after`): if it is further
-- behind, an earlier entry sits in the key's inbox where the target has not read it yet, and a
-- credit given in memory ahead of it would skip it. The entry then goes to the key like any other,
-- as it does when the source forgot the pair (`after` absent), and when the target would have to
-- remember one source more than `appliedMaxPartners`: the deposit decides that one.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local applyDelivery = require("./applyDelivery")
local deposit = require("./deposit")
local readCounters = require("./readCounters")
local readFloor = require("./readFloor")

type Answer = InboxTypes.DeliveryAnswer

local function hasRoom(state: InboxTypes.State, applied: { [string]: number }): boolean
    local recent = (state.host.services.clocks.time() - state.limits.appliedKeepSeconds) * 1000
    local remembered = 0
    for _, seq in applied do
        if seq >= recent then
            remembered += 1
        end
    end
    return remembered < state.limits.appliedMaxPartners
end

local function deliverEntry(state: InboxTypes.State, entry: InboxTypes.Delivery): Answer
    local host = state.host
    local target = host.sessionOf(entry.to)
    if target ~= nil then
        local applied = readCounters(host.zone(target, InboxFormat.ZONE_APPLIED))
        local known = applied[entry.from]
        local inMemory = known or 0
        local after = entry.after
        -- A source the target forgot is credited here only above its floor: at or below it the
        -- entry may be one it applied, and the deposit refuses it ("TooOld").
        local floor = readFloor(host.zone(target, InboxFormat.ZONE_APPLIED_FLOOR))
        local fresh = known == nil and entry.seq > floor and hasRoom(state, applied)
        if after ~= nil and inMemory == after and (known ~= nil or fresh) then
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
