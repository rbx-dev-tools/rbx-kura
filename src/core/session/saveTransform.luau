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
-- the request stays in the key. The holder closes its exits, then sends the save that releases.
-- A write that released by itself would leave the holder serving value from a record with no
-- owner until the reply came back.
local RecordTypes = require("../record/RecordTypes")
local readRecord = require("../record/readRecord")

export type Input = {
    sessionId: string,
    epoch: number,
    -- One more than the last revision sent.
    revision: number,
    -- The declared slices, encoded, by key.
    slices: { [string]: unknown },
    -- Migrations the load ran, to list in the record.
    migrations: { string },
    -- Whether this save releases the record: saving and releasing are one write (P4).
    release: boolean,
    -- The revisions of the releases this session sent, this one included.
    releaseRevisions: { [number]: boolean },
    -- The last revision this session saw saved.
    savedRevision: number,
    written: RecordTypes.Written,
    -- What the zones become in this write, from the zones the key holds: the zones of the
    -- plug-ins merged with the snapshot of memory, every other zone as it was (design 11.1).
    -- Pure: the service may run it several times.
    mergeZones: (stored: { [string]: unknown }) -> { [string]: unknown },
}

export type Seen = {
    outcome: "Saved" | "NotOwned",
    -- The key names this session as its owner.
    owned: boolean,
    -- The revision of this session the key holds, when its last write is of this session.
    stored: number?,
    -- A release this session sent is in the key.
    releaseLanded: boolean,
    -- A release request that targets this session is in the key.
    requested: boolean,
    -- A write this session saw saved is gone from the key.
    lost: boolean,
    -- The zones the key held, by name. None when the value was not a record.
    zones: { [string]: unknown },
}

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
    for key, slice in input.slices do
        data[key] = slice
    end
    local migrations = table.clone(meta.migrations)
    for _, name in input.migrations do
        if table.find(migrations, name) == nil then
            table.insert(migrations, name)
        end
    end
    local release = meta.release
    local targeted = release ~= nil and release.target == input.sessionId and release.targetEpoch == input.epoch
    seen.requested = targeted and not input.release
    local holder: string? = if input.release then nil else input.sessionId
    local written: RecordTypes.Record = {
        format = record.format,
        data = data,
        meta = {
            owner = { sessionId = holder, epoch = owner.epoch, renewCount = owner.renewCount + 1 },
            lastSession = { session = input.sessionId, revision = input.revision },
            -- A request for another session is dropped; one for this session stays until the release.
            release = if seen.requested then release else nil,
            migrations = migrations,
            written = input.written,
            erased = nil,
        },
        zones = input.mergeZones(record.zones),
    }
    return written, seen
end

return saveTransform
