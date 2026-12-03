-- Sends a player to another place or server through the library (requirement E9, design 23.1).
-- Yields. `send` is the game's call to `TeleportService`: the library names no Roblox API.
--
--   1. Value stops moving and the profile becomes read-only, as for a release (P4).
--   2. A slice a plug-in reserves and a collector feeds is waited for, a few seconds
--      (`awaitCollectable`): the write below is the last call of the collectors, and it is tried
--      once. A slice still reserved then cancels the teleport (`Busy`), and the session goes on.
--   3. One write saves and releases the record.
--   4. `Saved`: `send` is called, and only then. If it raises, the record is loaded again on this
--      server: it is free, so the load does not wait. When it cannot be (the player left, the
--      server closes), the mark of the teleport is removed (`dropHandoff`, A34).
--   5. `Failed`: the write cannot have landed. The teleport is cancelled and the session goes on,
--      with value unable to move until its next `Saved`, as after any failed save.
--   6. `Unknown`: the teleport is cancelled, and the next write of the session, sent at once in
--      the background (`resolveTeleport`), tells whether the release landed. The profile stays
--      read-only until then, so nothing the player does in between can be lost with a session
--      that turns out to be over.
--
-- A release asked for meanwhile (the game's `releaseAsync` for a player who left, a newer load of
-- the same record, the shutdown) takes the record: the player is not sent, whatever the write of
-- the teleport answered, and nothing is loaded again.
--
-- Nothing of value travels with the player: the destination loads the record, which it finds
-- free. `cancelled` says that the player left this server meanwhile; a record is not loaded again
-- for a player who is gone.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local announceCanMoveValue = require("./announceCanMoveValue")
local awaitCollectable = require("./awaitCollectable")
local dropHandoff = require("./dropHandoff")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local markReload = require("./markReload")
local reloadSession = require("./reloadSession")
local reopenSession = require("./reopenSession")
local resolveTeleport = require("./resolveTeleport")
local runSaveHooks = require("./runSaveHooks")
local safeRun = require("../../libraries/safeRun")
local scheduleSaves = require("./scheduleSaves")
local stateOf = require("./stateOf")

local function refuse(reason: KuraTypes.TeleportRefusal, detail: string?): KuraTypes.Result<nil>
    return { ok = false, reason = reason, detail = detail }
end

-- The teleport has no deadline of its own: the wait for a reserved slice is bounded by itself.
local function unbounded(): number
    return math.huge
end

local function teleportSession(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    send: () -> (),
    cancelled: (() -> boolean)?
): KuraTypes.Result<nil>
    local session = context.held[id]
    local lane = if session ~= nil then session.lane else nil
    if session == nil or lane == nil then
        return refuse("NotLoaded")
    elseif context.closing then
        return refuse("Closing")
    elseif session.state ~= "Held" then
        return refuse("Releasing")
    end

    -- The game's last word before the snapshot (A27), while its changes are still accepted.
    runSaveHooks(context, session, true, "Teleported")
    if session.state ~= "Held" then
        return refuse(if context.closing then "Closing" else "Releasing")
    end

    -- From here the data is read-only and no value leaves: the snapshot of the write below is
    -- what the destination will load. The teleport drives the writes of the session until it is
    -- settled, so the periodic save is disarmed.
    session.state = "Teleporting"
    -- What `released` says if this write releases the record; a release asked for meanwhile
    -- replaces it (A30).
    session.releaseReason = "Teleported"
    announceCanMoveValue(context, session)
    scheduleSaves(context, session)

    local collectable = awaitCollectable(context, session, unbounded)
    local outcome: SessionTypes.SaveOutcome? = nil
    if collectable and stateOf(session) == "Teleporting" then
        outcome = lane.ask("teleport").awaitAsync().outcome
    end
    local state = stateOf(session)
    if state == "Teleporting" then
        if outcome == nil then
            -- Nothing was sent: the session is held again, and whether value can move follows its lease.
            context.services.report.count("teleport.reserved", 1)
            reopenSession(context, session, "Teleporting")
            return refuse(
                "Busy",
                `a plug-in still reserved a slice with collectors after {context.times.reservedWait} s`
            )
        elseif outcome == "Unknown" then
            session.state = "Resolving"
            context.services.tasks.spawn(function()
                resolveTeleport(context, session, cancelled)
            end)
            return refuse("SaveUnknown")
        elseif outcome == "Failed" then
            reopenSession(context, session, "Teleporting")
            return refuse("SaveFailed")
        elseif outcome == "Saved" or outcome == "NotOwned" then
            -- Either ends the session, so neither is answered by one still in its teleport: a
            -- defect of the library. Nothing is known to be released, so the player stays.
            context.raise(`the write of a teleport answered {outcome} and left its session in its teleport`)
            reopenSession(context, session, "Teleporting")
            return refuse("SaveFailed")
        end
        return exhaustiveMatch(outcome)
    elseif session.releaseGate ~= nil or state ~= "Ended" then
        -- A release was asked for meanwhile, by the game, by a newer load or by the shutdown: it
        -- has the record, even when the write that released it was the teleport's own.
        return refuse(if context.closing then "Closing" else "Releasing")
    elseif session.endOutcome ~= "Saved" or session.releaseReason == "Requested" then
        -- Taken by another server, or handed over to one that asked for it.
        return refuse("NotOwned")
    elseif context.closing then
        return refuse("Closing")
    end

    -- From the call to teleport until its reload answered, a reload of the library may be on its
    -- way: a TeleportInitFailed that comes meanwhile waits for it instead of racing it.
    markReload(context, id, 1)
    local failure = safeRun(send)
    if failure == nil then
        markReload(context, id, -1)
        return { ok = true, value = nil }
    end
    local problem = failure.traceback
    -- The shutdown waits for the reload and the removal of the mark that may follow (E4).
    context.trailing += 1
    local reloaded, reason = reloadSession(context, id, cancelled)
    markReload(context, id, -1)
    if not reloaded then
        -- The player was not sent and the record is not held here: the mark goes (A34).
        dropHandoff(context, session)
    end
    context.trailing -= 1
    if reloaded then
        return refuse("SendFailed", problem)
    end
    return refuse("ReloadFailed", `{reason or "?"}, after the teleport raised: {problem}`)
end

return teleportSession
