-- What each zone of the module becomes in a write of the owner (design 4.2, 11.3). Pure, never
-- yields, and reads the snapshot of the save, never the live memory.
--
--   sent, applied    the larger of the stored and the snapshot's number, per partner the snapshot
--                    holds: a sequence number never goes down, whatever a tool or a restore left
--                    in the key. A partner only the key holds is kept above the snapshot's floor,
--                    and dropped at or below it: the owner forgot it (design 11.3, "Bounded
--                    memory")
--   sentFloor,       the larger of the stored and the snapshot's: a floor never goes down
--   appliedFloor
--   outbox, parked   the snapshot's: owner zones
--   inbox            the stored one, without the entries at or below the snapshot's `applied`.
--                    The save never takes this zone from memory: other servers add to it, and an
--                    entry leaves it only in the write that carries its effect and its mark. The
--                    floor removes nothing: an entry of a forgotten source in the inbox was
--                    deposited above the floor of its time and is still to be credited
--
-- A zone with nothing in it is removed from the record.
local InboxFormat = require("./InboxFormat")
local KuraTypes = require("../../KuraTypes")
local asTable = require("../../libraries/asTable")
local readCounters = require("./readCounters")
local readFloor = require("./readFloor")
local splitKey = require("./splitKey")

local function orAbsent(zone: { [unknown]: unknown }): unknown
    if next(zone) == nil then
        return nil
    end
    return zone
end

local function mergeCounters(stored: unknown, memory: unknown, floor: number): unknown
    local merged: { [unknown]: unknown } = {}
    local kept = readCounters(stored)
    for partner, seq in readCounters(memory) do
        merged[partner] = math.max(seq, kept[partner] or 0)
        kept[partner] = nil
    end
    for partner, seq in kept do
        if seq > floor then
            merged[partner] = seq
        end
    end
    return orAbsent(merged)
end

local function mergeFloor(stored: unknown, memory: unknown): unknown
    local floor = math.max(readFloor(stored), readFloor(memory))
    return if floor > 0 then floor else nil
end

local function mergeInbox(zone: string, stored: unknown, memory: unknown, save: KuraTypes.SaveContext): unknown
    if zone == InboxFormat.ZONE_SENT then
        return mergeCounters(stored, memory, readFloor(save.memory[InboxFormat.ZONE_SENT_FLOOR]))
    elseif zone == InboxFormat.ZONE_APPLIED then
        return mergeCounters(stored, memory, readFloor(save.memory[InboxFormat.ZONE_APPLIED_FLOOR]))
    elseif zone == InboxFormat.ZONE_SENT_FLOOR or zone == InboxFormat.ZONE_APPLIED_FLOOR then
        return mergeFloor(stored, memory)
    elseif zone ~= InboxFormat.ZONE_INBOX then
        local owned = asTable(memory)
        return if owned ~= nil then orAbsent(owned) else nil
    end
    local applied = readCounters(save.memory[InboxFormat.ZONE_APPLIED])
    local inbox: { [unknown]: unknown } = {}
    local entries: { [unknown]: unknown } = asTable(stored) or {}
    for key, value in entries do
        local source, seq = splitKey(key)
        -- What is not a delivery is kept: this build does not know what it is.
        if source == nil or seq == nil or seq > (applied[source] or 0) then
            inbox[key] = value
        end
    end
    return orAbsent(inbox)
end

return mergeInbox
