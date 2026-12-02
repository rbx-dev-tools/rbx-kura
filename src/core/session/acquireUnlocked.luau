-- Write 1 of the `unlocked` mode (design 18.2, requirement C3): there is no owner to take, so it
-- writes nothing. It reads the record, refuses one this build cannot hold (erased, unreadable, a
-- newer format, a migration that failed) or one of the session mode (`isSessionRecord`, as
-- "OtherMode"), and prepares the data of the session: defaults for a record that does not exist
-- yet. The same pure shape as `acquireTransform`, so the load loop runs it on its fresh read and
-- sends no call.
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local createRecord = require("../record/createRecord")
local isSessionRecord = require("../record/isSessionRecord")
local readClock = require("../record/readClock")
local readRecord = require("../record/readRecord")
local refuseAcquire = require("./refuseAcquire")

type Seen = SessionTypes.AcquireSeen

local function acquireUnlocked(input: SessionTypes.AcquireInput, value: unknown): (RecordTypes.Record?, Seen)
    -- A record that does not exist yet is prepared from the defaults, and is written by the first save.
    local record: RecordTypes.Record?, problem: RecordTypes.Problem? =
        createRecord(input.sessionId, input.written, nil), nil
    if value ~= nil then
        record, problem = readRecord(value)
        if record ~= nil and isSessionRecord(record) then
            return nil, refuseAcquire("OtherMode", "the record belongs to an instance of the session mode")
        end
    end
    if record == nil then
        return nil, refuseAcquire(problem or "Corrupt", "the stored value is not a record of a known format")
    end
    if record.meta.erased ~= nil then
        return nil, refuseAcquire("Erased", nil)
    end
    local prepared = input.prepare(record)
    if not prepared.ok then
        return nil, refuseAcquire(prepared.reason or "Corrupt", prepared.detail)
    end
    -- No write, so no count (A31): the count the record has, and new when the key was absent.
    local clock = readClock(record.zones)
    return nil,
        {
            outcome = "Acquired",
            adopted = false,
            epoch = 0,
            prepared = prepared,
            zones = record.zones,
            sessions = if clock ~= nil then clock.sessions else 0,
            isNew = value == nil,
        }
end

return acquireUnlocked
