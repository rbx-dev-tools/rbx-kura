-- Write 2 of the `unlocked` mode (design 18.2, requirement C3): the complete state of the session,
-- with no owner, no epoch and no lease. The last complete state written wins, whoever wrote the
-- one before. A pure function of the stored value and of the snapshot, like `saveTransform`.
--
--   not a record, erased                         nothing     NotOwned
--   lists a migration this build does not know   nothing     NotOwned (a newer build wrote it)
--   this session's revision is there already    nothing     Saved (a late copy of an older save, E2)
--   anything else, absent included               the record  Saved
--
-- A save never ends the session in this mode: another server's write is not a loss, it is the
-- rule. A release is the last save, and changes nothing else in the key.
local RecordFormat = require("../record/RecordFormat")
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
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
