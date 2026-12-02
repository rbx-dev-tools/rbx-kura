-- What a view knows of a record from the key alone (requirement A31, design 32.2): the count of
-- sessions of the zone `meta.clock`, the times and the carried ids of the key info of the read,
-- the numbers of each slice as stored, and the holder when a session owns it. Pure, and frozen
-- (A10): nothing in it can take the record or write to the key.
local KuraTypes = require("../../KuraTypes")
local RecordTypes = require("../record/RecordTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local parseSessionId = require("../naming/parseSessionId")
local readClock = require("../record/readClock")

local function storedInfo(record: RecordTypes.Record, facts: RecordTypes.KeyFacts?): KuraTypes.RecordInfo
    local clock = readClock(record.zones)
    local owner = record.meta.owner
    local holder: KuraTypes.RecordHolder? = nil
    local holderId = owner.sessionId
    if holderId ~= nil then
        -- The stamp of write 1 describes this holder only if it names its session.
        local stamp = if clock ~= nil then clock.holder else nil
        local own = if stamp ~= nil and stamp.session == holderId then stamp else nil
        local server = parseSessionId(holderId)
        holder = {
            server = server,
            place = if own ~= nil then own.place else nil,
            since = if own ~= nil then own.since else nil,
        }
    end
    local info: KuraTypes.RecordInfo = {
        isNew = false,
        -- A record from before the zone: its acquisitions, as its next load will count from.
        sessions = if clock ~= nil then clock.sessions else owner.epoch,
        created = if facts ~= nil then facts.created else nil,
        updated = if facts ~= nil then facts.updated else nil,
        -- A view acquires nothing: the time away is a session's (A20).
        loaded = nil,
        lastOwnerWrite = nil,
        awaySeconds = nil,
        cleared = false,
        format = record.format,
        versions = table.clone(record.meta.versions or {}),
        serializers = table.clone(record.meta.serializers or {}),
        userIds = if facts ~= nil then table.clone(facts.userIds) else {},
        metadata = if facts ~= nil then table.clone(facts.metadata) else {},
        holder = holder,
    }
    deepFreeze(info)
    return info
end

return storedInfo
