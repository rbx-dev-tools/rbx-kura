-- Ends a session, once: nothing is read, changed or written through it again (design 7.1).
-- `how` is "lost" when another server holds the record, or what the release ended with: "Saved",
-- "Requested", "NotOwned", "Unknown". The session leaves the tables of the instance before
-- anything is announced, so a listener that looks finds no session.
local SessionTypes = require("./SessionTypes")
local announceExits = require("./announceExits")
local attempt = require("../../libraries/attempt")

local function endSession(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    how: string,
    outcome: SessionTypes.SaveOutcome
)
    if session.state == "Ended" then
        return
    end
    local wasLoaded = context.held[session.id] == session
    session.state = "Ended"
    session.endOutcome = outcome
    if context.sessions[session.path] == session then
        context.sessions[session.path] = nil
    end
    if wasLoaded then
        context.held[session.id] = nil
    end
    announceExits(context, session)
    local cancelSave = session.cancelSaveTimer
    if cancelSave ~= nil then
        session.cancelSaveTimer = nil
        cancelSave()
    end
    local cleanups = session.cleanups
    session.cleanups = {}
    for _, cleanup in cleanups do
        local problem = attempt(cleanup)
        if problem ~= nil then
            context.raise(problem)
        end
    end
    if wasLoaded then
        if how == "lost" then
            context.signals.sessionLost.fire(session.id)
        else
            context.signals.released.fire(session.id, how)
        end
    end
    session.ended.open(how)
end

return endSession
