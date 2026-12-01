-- Write 2 of the `unlocked` mode (design 18.2, requirement C3): the slices this session changed,
-- with no owner, no epoch and no lease. Every other slice keeps the value the key holds, so a
-- server that only read a slice never writes its copy over another server's change: the last write
-- wins per slice, and only among the servers that changed it. A pure function of the stored value
-- and of the snapshot, like `saveTransform`.
--
--   not a record, erased                         nothing     NotOwned
--   a record of the session mode                 nothing     NotOwned (isSessionRecord)
--   lists a migration this build does not know   nothing     NotOwned (a newer build wrote it)
--   this session's revision is there already    nothing     Saved (a late copy of an older save, E2)
--   anything else, absent included               the record  Saved
--
-- A save never ends the session in this mode: another server's write is not a loss, it is the
-- rule. A release is the last save, and changes nothing else in the key.
local RecordFormat = require("../record/RecordFormat")
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local isSessionRecord = require("../record/isSessionRecord")
local migrationSlice = require("../slices/migrationSlice")
local readRecord = require("../record/readRecord")

type Seen = SessionTypes.SaveSeen

local function saw(outcome: "Saved" | "NotOwned", stored: number?, zones: { [string]: unknown }): Seen
    return {
        outcome = outcome,
        owned = outcome == "Saved",
        stored = stored,
        releaseLanded = false,
        requested = false,
        lost = false,
        zones = zones,
    }
end

local function saveUnlocked(input: SessionTypes.SaveInput, value: unknown): (RecordTypes.Record?, Seen)
    local record: RecordTypes.Record = {
        format = RecordFormat.FORMAT,
        data = {},
        meta = { owner = { sessionId = nil, epoch = 0, renewCount = 0 }, migrations = {} },
        zones = {},
    }
    if value ~= nil then
        local read = readRecord(value)
        if read == nil or read.meta.erased ~= nil then
            return nil, saw("NotOwned", nil, {})
        elseif isSessionRecord(read) then
            -- A session took the record since this one read it: its value is not for this mode.
            return nil, saw("NotOwned", nil, read.zones)
        end
        record = read
    end
    local meta = record.meta
    for _, listed in meta.migrations do
        if input.isUnknownMigration(listed) then
            -- A newer build migrated the record since this session read it: its data is never
            -- written over with an older shape (S3). The session ends, as a lost one.
            return nil, saw("NotOwned", nil, record.zones)
        end
    end
    local last = meta.lastSession
    local stored: number? = if last ~= nil and last.session == input.sessionId then last.revision else nil
    if stored ~= nil and stored >= input.revision then
        return nil, saw("Saved", stored, record.zones)
    end
    -- The stored data, with each slice this session changed replaced. Unknown slices stay (S1).
    local data = table.clone(record.data)
    -- A slice a record migration of the load moved elsewhere leaves the key with the write that
    -- stores where it went (S6): the load listed it as changed, like the slices it wrote.
    local removed: { string } = input.removed or {}
    for _, key in removed do
        if input.changed[key] then
            data[key] = nil
        end
    end
    for key, slice in input.slices do
        if input.changed[key] then
            data[key] = slice
        end
    end
    -- A migration is listed with the slice it shaped: a slice left as stored keeps its own list.
    local migrations = table.clone(meta.migrations)
    for _, name in input.migrations do
        local key = migrationSlice(name)
        if key ~= nil and input.changed[key] and table.find(migrations, name) == nil then
            table.insert(migrations, name)
        end
    end
    local written: RecordTypes.Record = {
        format = record.format,
        data = data,
        meta = {
            owner = meta.owner,
            lastSession = { session = input.sessionId, revision = input.revision },
            release = nil,
            migrations = migrations,
            written = input.written,
            erased = nil,
        },
        zones = input.mergeZones(record.zones),
    }
    return written, saw("Saved", stored, record.zones)
end

return saveUnlocked
