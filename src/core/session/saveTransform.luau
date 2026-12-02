-- Write 2: save, renew, release (design 6.2). A pure function of the stored value and of a
-- snapshot taken when the call was made. Returns the record to write, or nil to write nothing,
-- and what it saw.
--
--   absent, not a record, erased                          nothing     NotOwned
--   not mine, lastSession is a release this session sent  nothing     Saved (the release landed)
--   no owner, another session, another epoch              nothing     NotOwned
--   mine, lastSession.revision >= this revision           nothing     Saved (it landed already)
--   mine, lastSession.revision under a confirmed one      nothing     NotOwned, a write is lost
--   mine                                                  the record  Saved
--
-- "Mine" is the session id and the epoch together. An absent lock fails it: an absent lock is
-- nobody's, never "still ours" (P1). The revision check is what stops a copy of an old save that
-- the service runs late from putting older data back (E2).
--
-- A release request for this session is reported, not obeyed: the write is an ordinary save and
-- the request stays in the key. The holder stops value moving, then sends the save that releases.
-- A write that released by itself would leave the holder serving value from a record with no
-- owner until the reply came back.
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local readRecord = require("../record/readRecord")

type Input = SessionTypes.SaveInput

type Seen = SessionTypes.SaveSeen

local function saw(outcome: "Saved" | "NotOwned", owned: boolean, stored: number?, zones: { [string]: unknown }): Seen
    return {
        outcome = outcome,
        owned = owned,
        stored = stored,
        releaseLanded = false,
        requested = false,
        lost = false,
        zones = zones,
    }
end

local function ownerStamp(input: Input): RecordTypes.Written
    local written = table.clone(input.written)
    written.owner = input.owner
    return written
end

local function saveTransform(input: Input, value: unknown): (RecordTypes.Record?, Seen)
    local record = if value ~= nil then readRecord(value) else nil
    if record == nil or record.meta.erased ~= nil then
        return nil, saw("NotOwned", false, nil, {})
    end
    local meta = record.meta
    local owner, last = meta.owner, meta.lastSession
    local stored: number? = if last ~= nil and last.session == input.sessionId then last.revision else nil
    local mine = owner.sessionId == input.sessionId and owner.epoch == input.epoch
    -- Write 1 of a later owner leaves `lastSession` as it is: until that owner saves, the key
    -- still shows that the last write of an owner was this release.
    if not mine and stored ~= nil and input.releaseRevisions[stored] then
        local landed = saw("Saved", false, stored, record.zones)
        landed.releaseLanded = true
        return nil, landed
    end
    if not mine then
        return nil, saw("NotOwned", false, stored, record.zones)
    end
    if stored ~= nil and stored >= input.revision then
        return nil, saw("Saved", true, stored, record.zones)
    end
    if (stored or 0) < input.savedRevision then
        local gone = saw("NotOwned", true, stored, record.zones)
        gone.lost = true
        return nil, gone
    end

    local seen = saw("Saved", true, stored, record.zones)
    -- The stored data, with each slice this build declares replaced. Unknown slices stay (S1).
    local data = table.clone(record.data)
    -- Each slice written carries its numbers; a slice this build does not write keeps its own (S1).
    local versions: { [string]: number } = table.clone(meta.versions or {})
    local serializers: { [string]: number } = table.clone(meta.serializers or {})
    -- A retired slice leaves the key with this write, its number one above its list (S6).
    local removed: { string } = input.removed or {}
    for _, key in removed do
        data[key] = nil
        versions[key] = input.versions[key]
        serializers[key] = input.serializers[key]
    end
    for key, slice in input.slices do
        data[key] = slice
        versions[key] = input.versions[key]
        serializers[key] = input.serializers[key]
    end
    local release = meta.release
    local targeted = release ~= nil and release.target == input.sessionId and release.targetEpoch == input.epoch
    seen.requested = targeted and not input.release
    local holder: string? = if input.release then nil else input.sessionId
    local written: RecordTypes.Record = {
        format = record.format,
        data = data,
        meta = {
            owner = {
                sessionId = holder,
                epoch = owner.epoch,
                renewCount = owner.renewCount + 1,
                lease = if holder ~= nil then input.lease else nil,
                -- The release of a teleport (design 35.4): the destination keeps the data.
                handoff = if holder == nil and input.handoff then true else nil,
            },
            lastSession = { session = input.sessionId, revision = input.revision },
            -- A request for another session is dropped; one for this session stays until the release.
            release = if seen.requested then release else nil,
            versions = versions,
            serializers = serializers,
            -- An owner write when the session is a player's (A20): the next write folds its stamp.
            written = ownerStamp(input),
            erased = nil,
        },
        zones = input.mergeZones(record.zones),
    }
    return written, seen
end

return saveTransform
