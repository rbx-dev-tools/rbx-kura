-- Ends a session, once: nothing is read, changed or written through it again (design 7.1).
-- `how` is "lost" when another server holds the record, or what the release ended with: "Saved",
-- "Requested", "NotOwned", "Unknown"; `released` adds why it ended (A30). The session leaves the tables of the instance before
-- anything is announced, so a listener that looks finds no session. A session lost, and a release
-- whose write did not land for sure, are problems the game is told of (X8).
--
-- `between` runs once the session is out of the tables and before anyone is told: a save that
-- ends its session tells the plug-ins of the save there, so they hear of the write first and of
-- the end second, and find the session no longer held in both.
local SessionTypes = require("./SessionTypes")
local announceCanMoveValue = require("./announceCanMoveValue")
local reportProblem = require("../report/reportProblem")
local safeRun = require("../../libraries/safeRun")

local function endSession(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    how: string,
    outcome: SessionTypes.SaveOutcome,
    between: (() -> ())?
)
    if session.state == "Ended" then
        return
    end
    local wasLoaded = context.held[session.id] == session
    local wasAcquired = context.acquired[session.sessionId] == session
    session.state = "Ended"
    session.endOutcome = outcome
    if context.sessions[session.path] == session then
        context.sessions[session.path] = nil
    end
    if wasLoaded then
        context.held[session.id] = nil
    end
    if wasAcquired then
        context.acquired[session.sessionId] = nil
    end
    announceCanMoveValue(context, session)
    local cancelSave = session.cancelSaveTimer
    if cancelSave ~= nil then
        session.cancelSaveTimer = nil
        cancelSave()
    end
    if between ~= nil then
        between()
    end
    local cleanups = session.cleanups
    session.cleanups = {}
    for _, cleanup in cleanups do
        local failure = safeRun(cleanup)
        if failure ~= nil then
            context.raise(failure.traceback)
        end
    end
    if wasAcquired then
        for _, listener in table.clone(context.endListeners) do
            local failure = safeRun(function()
                listener(session.handle)
            end)
            if failure ~= nil then
                context.raise(failure.traceback)
            end
        end
    end
    if wasLoaded then
        if how == "lost" then
            reportProblem(
                context,
                "SessionLost",
                session.id,
                "another server took the record while this one held it: changes since the last landed save are lost",
                nil,
                nil
            )
            context.signals.sessionLost.fire(session.id)
        else
            if how == "NotOwned" or how == "Unknown" then
                reportProblem(
                    context,
                    "ReleaseFailed",
                    session.id,
                    if how == "NotOwned"
                        then "another server took the record before its release landed: changes since the last landed save are lost"
                        else "the release gave up with no save landed for sure: changes since the last landed save may be lost",
                    nil,
                    nil
                )
            end
            context.signals.released.fire(session.id, how, session.releaseReason)
        end
    end
    session.ended.open(how)
end

return endSession
