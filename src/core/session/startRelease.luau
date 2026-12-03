-- Asks for the release of a session and returns the gate of the call that will serve it, or nil
-- when there is nothing to release: the session ended, or never held the record. Its answer is
-- then `session.endOutcome`.
--
-- Value stops moving at once, before anything is sent (design 7.2): from here the data is read
-- only, so no edit is lost between the snapshot and the reply. The release goes through the
-- session's lane: a save in flight is followed by it, a queued save becomes it, and nothing
-- removes it.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("./SessionTypes")
local announceCanMoveValue = require("./announceCanMoveValue")
local readStamp = require("../../libraries/readStamp")
local runSaveHooks = require("./runSaveHooks")

local function startRelease(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    reason: SessionTypes.ReleaseReason
): LibraryTypes.Gate<SessionTypes.Answer>?
    local asked = session.releaseGate
    if asked ~= nil then
        return asked
    end
    local lane = session.lane
    -- A session in a teleport is released like a held one: the release follows the write of the
    -- teleport in the lane, and takes the record whatever that write answered.
    local releasable = session.state == "Held" or session.state == "Teleporting" or session.state == "Resolving"
    if not releasable or lane == nil then
        return nil
    end
    -- The game's last word before the snapshot (A27), while its changes are still accepted. A hook
    -- that released the record itself has started what this call would.
    runSaveHooks(context, session, true, reason)
    if session.releaseGate ~= nil then
        return session.releaseGate
    elseif session.state == "Ended" or session.state == "Releasing" then
        return nil
    end
    session.state = "Releasing"
    session.releaseReason = reason
    session.releaseStart = readStamp(context.services.clocks)
    announceCanMoveValue(context, session)
    local gate = lane.ask("release")
    session.releaseGate = gate
    -- Over when the call that serves it returns (`loadSession`), which may be after the session
    -- ended: the shutdown waits for it (E4).
    context.trailing += 1
    return gate
end

return startRelease
