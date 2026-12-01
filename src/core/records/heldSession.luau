-- The session this server holds on an id, while it holds it and nothing releases it: the only
-- sessions a step of a creation or a deletion writes to (N8).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")

local function heldSession(context: SessionTypes.Context, id: PlayerDataTypes.Id): SessionTypes.Session?
    local session = context.held[id]
    if session ~= nil and session.state == "Held" then
        return session
    end
    return nil
end

return heldSession
