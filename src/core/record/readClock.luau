-- The zone `meta.clock` of a record (requirement A31, design 32.2), narrowed from what the key
-- holds: nil when the zone is absent or is not one this build can read, so a record written
-- before it, or by a newer build that changed it, never raises here. The fields of the fold (A20,
-- design 29.5) are nil when absent or unreadable.
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")
local asTable = require("../../libraries/asTable")
local isFiniteNumber = require("../../libraries/isFiniteNumber")

local function isCount(value: unknown): boolean
    return type(value) == "number" and value >= 0 and value == math.floor(value)
end

local function readClock(zones: { [string]: unknown }): RecordTypes.Clock?
    local fields = asTable(zones[RecordFormat.CLOCK_ZONE])
    if fields == nil then
        return nil
    end
    local sessions, ownerWrite, epoch = fields.sessions, fields.ownerWrite, fields.epoch
    if type(sessions) ~= "number" or not isCount(sessions) then
        return nil
    end
    local clock: RecordTypes.Clock = { sessions = sessions, holder = nil, ownerWrite = nil, epoch = nil }
    if type(ownerWrite) == "number" and isFiniteNumber(ownerWrite) and ownerWrite >= 0 then
        clock.ownerWrite = ownerWrite
    end
    if type(epoch) == "number" and isCount(epoch) then
        clock.epoch = epoch
    end
    local holder = asTable(fields.holder)
    local session = if holder then holder.session else nil
    local place = if holder then holder.place else nil
    local since = if holder then holder.since else nil
    if type(session) == "string" and type(place) == "number" and type(since) == "number" then
        clock.holder = { session = session, place = place, since = since }
    end
    return clock
end

return readClock
