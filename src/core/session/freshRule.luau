-- How write 1 of a load clears the record it takes under `freshOnJoin` (design 35.4), or nil when
-- it clears nothing: the option off, a quiet load (a tool's, never a player's), a world record. A
-- profile is cleared unless a teleport released it, and names its visit with the id of this
-- load's session.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")

local function freshRule(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    mode: KuraTypes.LoadMode
): SessionTypes.FreshRule?
    if not context.settings.freshOnJoin or mode == "quiet" then
        return nil
    end
    if type(session.id) == "number" then
        return { by = "handoff", visit = session.sessionId }
    end
    return nil
end

return freshRule
