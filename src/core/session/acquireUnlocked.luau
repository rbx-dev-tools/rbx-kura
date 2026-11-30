-- Write 1 of the `unlocked` mode (design 18.2, requirement C3): there is no owner to take, so it
-- writes nothing. It reads the record, refuses one this build cannot hold (erased, unreadable, a
-- newer format, a migration that failed) and prepares the data of the session: defaults for a
-- record that does not exist yet. The same pure shape as `acquireTransform`, so the load loop
-- runs it on its fresh read and sends no call.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local createRecord = require("../record/createRecord")
local readRecord = require("../record/readRecord")

type Seen = SessionTypes.AcquireSeen

local function refused(reason: PlayerDataTypes.Reason, detail: string?): Seen
    return { outcome = "Refused", reason = reason, detail = detail, adopted = false, epoch = 0 }
end

local function acquireUnlocked(input: SessionTypes.AcquireInput, value: unknown): (RecordTypes.Record?, Seen)
    -- A record that does not exist yet is prepared from the defaults, and is written by the first save.
    local record: RecordTypes.Record?, problem: RecordTypes.Problem? = createRecord(input.sessionId, input.written), nil
    if value ~= nil then
        record, problem = readRecord(value)
    end
    if record == nil then
        return nil, refused(problem or "Corrupt", "the stored value is not a record of a known format")
    end
    if record.meta.erased ~= nil then
        return nil, refused("Erased", nil)
    end
    local prepared = input.prepare(record)
    if not prepared.ok then
        return nil, refused(prepared.reason or "Corrupt", prepared.detail)
    end
    return nil, { outcome = "Acquired", adopted = false, epoch = 0, prepared = prepared, zones = record.zones }
end

return acquireUnlocked
