-- The deliveries of a held source record, made the first time they are asked for and dropped when
-- its session ends.
local InboxTypes = require("./InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

local function sourceOf(state: InboxTypes.State, session: PlayerDataTypes.Session): InboxTypes.Source
    local source = state.sources[session.sessionId]
    if source == nil then
        local created: InboxTypes.Source = {
            session = session,
            durable = {},
            unsent = {},
            pendings = {},
            attempts = {},
            retryAt = {},
            blocked = {},
            running = false,
            stirred = false,
            saving = false,
        }
        state.sources[session.sessionId] = created
        return created
    end
    return source
end

return sourceOf
