-- Releases the session this server has on a record, whatever its state, and waits for the end
-- (N8): nil when there was none or it ended with the record saved, otherwise the reason a step
-- that needs the record free cannot go on. Yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local startRelease = require("../session/startRelease")
local stateOf = require("../session/stateOf")

local function releaseHere(
    context: SessionTypes.Context,
    session: SessionTypes.Session?,
    reason: SessionTypes.ReleaseReason
): PlayerDataTypes.Reason?
    if session == nil or session.state == "Ended" then
        return nil
    end
    local release = startRelease(context, session, reason)
    if release == nil then
        -- Still loading: it ends by itself, or holds the record, within the bound of a load.
        session.ended.awaitFor(context.services.tasks.delay, SessionFormat.LOAD_TIMEOUT_SECONDS)
        return if stateOf(session) == "Ended" then nil else "Busy"
    end
    local outcome = release.await().outcome
    if outcome == "Saved" or outcome == "NotOwned" then
        -- NotOwned: the record was taken from this session, which holds nothing any more; the
        -- fence that follows finds out who holds it now.
        return nil
    elseif outcome == "Unknown" then
        return "SaveUnknown"
    end
    return "SaveFailed"
end

return releaseHere
