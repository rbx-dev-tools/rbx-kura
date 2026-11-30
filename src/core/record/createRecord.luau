-- The record of a key that never existed, taken by the session that found it absent: epoch 1,
-- no data. The data of the session reaches the key with its first save (design 6.1).
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")

local function createRecord(sessionId: string, written: RecordTypes.Written): RecordTypes.Record
    return {
        format = RecordFormat.FORMAT,
        data = {},
        meta = {
            owner = { sessionId = sessionId, epoch = 1, renewCount = 0 },
            migrations = {},
            written = written,
        },
        zones = {},
    }
end

return createRecord
