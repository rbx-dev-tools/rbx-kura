-- A session ended: what the module kept for it goes. The transfers it had not seen confirmed
-- settle as unresolved, because the keys cannot say yet: an entry a saved write carried is in
-- the key and will be delivered by the next owner of the source, and one no saved write carried
-- never left. Every delivery loop is woken, since the record may have been a target.
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local wakeSources = require("./wakeSources")

local function endSource(state: InboxTypes.State, session: KuraTypes.Session)
    wakeSources(state)
    local source = state.sources[session.sessionId]
    state.sources[session.sessionId] = nil
    state.savedApplied[session.sessionId] = nil
    state.creditedAt[session.sessionId] = nil
    if source ~= nil then
        local pendings = source.pendings
        source.pendings = {}
        for _, control in pendings do
            control.settle("unresolved", { ok = false, reason = "SessionEnded" })
        end
    end
end

return endSource
