-- Loads again, on this server, a record the library released for a teleport that did not happen
-- (requirement E9): the call to teleport raised, or the release landed behind an unknown outcome.
-- Yields. The record is free, so the load does not wait for a takeover. Returns whether the
-- record is held again, and the reason of the load when it is not.
--
-- A player who left meanwhile (`cancelled`) has nothing to load. A load that fails for any other
-- reason leaves a player in this server with no session: it is announced as `sessionLost`, which
-- is what that player is to the game, counted, and reported as a `SessionLost` problem (X8).
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local answerLoadRefused = require("./answerLoadRefused")
local loadSession = require("./loadSession")
local markReload = require("./markReload")
local reportProblem = require("../report/reportProblem")

local function reloadSession(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    cancelled: (() -> boolean)?
): (boolean, KuraTypes.Reason?)
    if cancelled ~= nil and cancelled() then
        return false, "Cancelled"
    end
    -- Counted while it runs: the `loaded` it announces is the library's own (`host.reloading`).
    markReload(context, id, 1)
    local session, reason: KuraTypes.Reason? = loadSession(context, id, cancelled, "ask")
    markReload(context, id, -1)
    if session ~= nil then
        return true, nil
    end
    answerLoadRefused(context, id, reason or "Cancelled", cancelled ~= nil and cancelled())
    if reason ~= "Cancelled" and reason ~= "Closing" then
        local report = context.services.report
        report.count("teleport.reloadFailed", 1)
        reportProblem(
            context,
            "SessionLost",
            id,
            `the record could not be loaded again after a teleport that did not happen ({reason or "?"}): `
                .. "the player has no session here",
            nil,
            nil
        )
        context.signals.sessionLost.fire(id)
    end
    return false, reason
end

return reloadSession
