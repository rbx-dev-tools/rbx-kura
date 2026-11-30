-- What each zone of the module becomes in a write of the owner (design 4.2, 11.3). Pure, never
-- yields, and reads the snapshot of the save, never the live memory.
--
--   sent, applied    the larger of the stored and the snapshot's number, per partner: a sequence
--                    number never goes down, whatever a tool or a restore left in the key
--   outbox, parked   the snapshot's: owner zones
--   inbox            the stored one, without the entries at or below the snapshot's `applied`.
--                    The save never takes this zone from memory: other servers add to it, and an
--                    entry leaves it only in the write that carries its effect and its mark
--
-- A zone with nothing in it is removed from the record.
local InboxFormat = require("./InboxFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local asTable = require("../../libraries/asTable")
local readCounters = require("./readCounters")
local readDelivery = require("./readDelivery")

local function orAbsent(zone: { [unknown]: unknown }): unknown
    if next(zone) == nil then
        return nil
    end
    return zone
end

local function mergeCounters(stored: unknown, memory: unknown): unknown
    local merged: { [unknown]: unknown } = {}
    local kept = readCounters(stored)
    for partner, seq in readCounters(memory) do
        merged[partner] = math.max(seq, kept[partner] or 0)
        kept[partner] = nil
    end
    for partner, seq in kept do
        merged[partner] = seq
    end
    return orAbsent(merged)
end

local function mergeInbox(zone: string, stored: unknown, memory: unknown, save: PlayerDataTypes.SaveContext): unknown
    if zone == InboxFormat.ZONE_SENT or zone == InboxFormat.ZONE_APPLIED then
        return mergeCounters(stored, memory)
    elseif zone ~= InboxFormat.ZONE_INBOX then
        local owned = asTable(memory)
        return if owned ~= nil then orAbsent(owned) else nil
    end
    local applied = readCounters(save.memory[InboxFormat.ZONE_APPLIED])
    local inbox: { [unknown]: unknown } = {}
    local entries: { [unknown]: unknown } = asTable(stored) or {}
    for key, value in entries do
        local delivery = readDelivery(value)
        -- What is not a delivery is kept: this build does not know what it is.
        if delivery == nil or delivery.seq > (applied[delivery.from] or 0) then
            inbox[key] = value
        end
    end
    return orAbsent(inbox)
end

return mergeInbox
