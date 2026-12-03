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
-- shutdown, takes over: nothing is loaded again after it.
local SessionTypes = require("./SessionTypes")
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
    if landed and not context.closing then
        reloadSession(context, session.id, cancelled)
    end
end

return resolveTeleport
