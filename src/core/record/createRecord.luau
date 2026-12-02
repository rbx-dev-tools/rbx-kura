-- The record of a key that never existed, taken by the session that found it absent: epoch 1,
-- no data. The data of the session reaches the key with its first save (design 6.1).
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")

-- `lease` is the lease of the session that takes it (`owner.lease`), nil for a record nobody owns.
local function createRecord(sessionId: string, written: RecordTypes.Written, lease: number?): RecordTypes.Record
    return {
        format = RecordFormat.FORMAT,
        data = {},
        meta = {
            owner = { sessionId = sessionId, epoch = 1, renewCount = 0, lease = lease },
            written = written,
        },
        zones = {},
    }
end

return createRecord
