-- What this server knows of a record it holds (requirement A31, design 32.2), from the memory of
-- its session and with no request: the count of sessions write 1 left, the numbers of each slice
-- its saves write, and what the key info of the last write or read of the session said. A new
-- table each call, frozen (A10): the copies keep the session's own tables out of a game's hands.
local KuraTypes = require("../../KuraTypes")
local RecordFormat = require("../record/RecordFormat")
local SessionTypes = require("./SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")

local function sessionInfo(session: SessionTypes.Session): KuraTypes.RecordInfo
    local facts = session.keyFacts
    -- The time away (A20): two stamps of the service's clock on one key, never a server's clock.
    local loaded, ownerWrite = session.loaded, session.ownerWrite
    local info: KuraTypes.RecordInfo = {
        isNew = session.isNew,
        sessions = session.sessions,
        cleared = session.cleared,
        created = if facts ~= nil then facts.created else nil,
        updated = if facts ~= nil then facts.updated else nil,
        loaded = session.loaded,
        lastOwnerWrite = if loaded ~= nil then ownerWrite else nil,
        awaySeconds = if loaded ~= nil and ownerWrite ~= nil then math.max(0, loaded - ownerWrite) else nil,
        format = RecordFormat.FORMAT,
        versions = table.clone(session.versions),
        serializers = table.clone(session.serializers),
        userIds = if facts ~= nil then table.clone(facts.userIds) else {},
        metadata = if facts ~= nil then table.clone(facts.metadata) else {},
        -- This server holds it: no other holder to name.
        holder = nil,
    }
    deepFreeze(info)
    return info
end

return sessionInfo
