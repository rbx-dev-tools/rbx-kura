-- Whether a record belongs to the `session` mode (requirement C3): it has an owner, a release
-- request, or an epoch, which only an acquisition raises. An `unlocked` instance never writes such
-- a record, so an instance of each mode under one `game` cannot write into the other's records: a
-- record of the session mode holds value, and its owner, lease and release request are not for an
-- instance with no lease to change.
local RecordTypes = require("./RecordTypes")

local function isSessionRecord(record: RecordTypes.Record): boolean
    local meta = record.meta
    return meta.owner.sessionId ~= nil or meta.owner.epoch > 0 or meta.release ~= nil
end

return isSessionRecord
