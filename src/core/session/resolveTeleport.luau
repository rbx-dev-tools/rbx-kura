-- Settles a teleport whose save-and-release write has an unknown outcome (design 23.1, step 5,
-- and 8.2). Yields: it runs in a thread of its own. The session sends ordinary saves, at the pace
-- of the retries of a failed save, until one of them speaks:
--
--   it commits                 the release had not landed, and can no longer land (the revision
--                              check cancels it): the session is held again (`saveSession`
--                              reopens it), and the teleport stays cancelled
--   it finds its own release   the release had landed: the session is over, and the record, which
--   in the key                 is free, is loaded again on this server at once
--   the record was taken       the session is lost, as after any save
--
-- Until then the profile stays read-only. A release asked for meanwhile, by the game or by the
-- shutdown, takes over: nothing is loaded again after it. A release that landed and was not
-- loaded again removes the mark of the teleport (`dropHandoff`, A34).
local SessionTypes = require("./SessionTypes")
local dropHandoff = require("./dropHandoff")
local elapsedSince = require("../../libraries/elapsedSince")
local reloadSession = require("./reloadSession")

local function resolveTeleport(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    cancelled: (() -> boolean)?
)
    local services = context.services
    local lane = session.lane
    while lane ~= nil and session.state == "Resolving" do
        local due = session.due
        services.tasks.wait(math.max(due.after - elapsedSince(due.from, services.clocks), 0))
        if session.state ~= "Resolving" then
            break
        end
        lane.ask("save").awaitAsync()
    end
    local landed = session.state == "Ended" and session.endOutcome == "Saved" and session.releaseGate == nil
    if landed then
        -- The session ended, and may still owe the removal of the mark: the shutdown waits for
        -- what follows (E4). The save that ended it resumed this thread at once, so nothing ran
        -- in between.
        context.trailing += 1
        local reloaded = false
        if not context.closing then
            reloaded = reloadSession(context, session.id, cancelled)
        end
        -- Not loaded again here (the player left, the server closes, the load failed): the
        -- player was not sent, so the mark of the teleport goes (A34).
        if not reloaded then
            dropHandoff(context, session)
        end
        context.trailing -= 1
    end
end

return resolveTeleport
