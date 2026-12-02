-- How write 1 of a load clears the record it takes under `freshOnJoin` (design 35.4), or nil when
-- it clears nothing: the option off, a quiet load (a tool's, never a player's), a world record. A
-- profile is cleared unless a teleport released it, and names its visit with the id of this
-- load's session. A slot or a member record follows the profile of its player this server holds:
-- cleared unless it started fresh in the same visit, so what the player did since they joined is
-- kept across teleports and the rest is not. With no profile held here, or one that did not start
-- fresh, the visit is unknown and nothing is cleared.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local kindOf = require("../naming/kindOf")
local readVisit = require("../record/readVisit")

local function freshRule(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    mode: KuraTypes.LoadMode
): SessionTypes.FreshRule?
    if not context.settings.freshOnJoin or mode == "quiet" then
        return nil
    end
    local kind = kindOf(session.id)
    if kind == "player" then
        return { by = "handoff", visit = session.sessionId }
    elseif (kind == "slot" or kind == "member") and session.userId ~= nil then
        local profile = context.held[session.userId]
        local visit = if profile ~= nil then readVisit(profile.zones) else nil
        return if visit ~= nil then { by = "visit", visit = visit } else nil
    end
    return nil
end

return freshRule
