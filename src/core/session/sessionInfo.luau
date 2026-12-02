-- What this server knows of a record it holds (requirement A31, design 32.2), from the memory of
-- its session and with no request: the count of sessions write 1 left, and the stamps of the key
-- info of the last write or read of the session. A new table each call, frozen (A10).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")

local function sessionInfo(session: SessionTypes.Session): PlayerDataTypes.RecordInfo
    local facts = session.keyFacts
    local info: PlayerDataTypes.RecordInfo = {
        isNew = session.isNew,
        sessions = session.sessions,
        created = if facts ~= nil then facts.created else nil,
        updated = if facts ~= nil then facts.updated else nil,
    }
    deepFreeze(info)
    return info
end

return sessionInfo
