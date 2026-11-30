-- Sends a player to another place or server through the library (requirement E9, design 23.1).
-- Yields. `send` is the game's call to `TeleportService`: the library names no Roblox API.
--
--   1. The exits close and the profile becomes read-only, as for a release (P4).
--   2. One write saves and releases the record.
--   3. `Saved`: `send` is called, and only then. If it raises, the record is loaded again on this
--      server: it is free, so the load does not wait.
--   4. `Failed`: the write cannot have landed. The teleport is cancelled and the session goes on,
--      with its exits closed until its next `Saved`, as after any failed save.
--   5. `Unknown`: the teleport is cancelled, and the next write of the session, sent at once in
--      the background (`resolveTeleport`), tells whether the release landed. The profile stays
--      read-only until then, so nothing the player does in between can be lost with a session
--      that turns out to be over.
--
-- Nothing of value travels with the player: the destination loads the record, which it finds
-- free. `cancelled` says that the player left this server meanwhile; a record is not loaded again
-- for a player who is gone.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local announceExits = require("./announceExits")
local reloadSession = require("./reloadSession")
local reopenSession = require("./reopenSession")
local resolveTeleport = require("./resolveTeleport")
local scheduleSaves = require("./scheduleSaves")

local function refuse(reason: PlayerDataTypes.TeleportRefusal, detail: string?): PlayerDataTypes.Result<nil>
    -- The reason of a `Result` is a plain string until every reason is one union (A13).
    local text: string = reason
    return { ok = false, reason = text, detail = detail }
end

-- The state of a session as it is now. A wait may have changed it, which one solver does not
-- see: it keeps the state a check made before the wait had narrowed it to.
local function stateOf(session: SessionTypes.Session): SessionTypes.State
    return session.state
end

local function teleportSession(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    send: () -> (),
    cancelled: (() -> boolean)?
): PlayerDataTypes.Result<nil>
    local session = context.held[id]
    local lane = if session ~= nil then session.lane else nil
    if session == nil or lane == nil then
        return refuse("NotLoaded")
    elseif context.closing then
        return refuse("Closing")
    elseif session.state ~= "Held" then
        return refuse("Releasing")
    end

    -- From here the data is read-only and no value leaves: the snapshot of the write below is
    -- what the destination will load. The teleport drives the writes of the session until it is
    -- settled, so the periodic save is disarmed.
    session.state = "Teleporting"
    announceExits(context, session)
    scheduleSaves(context, session)

    local outcome = lane.ask("teleport").await().outcome
    local state = stateOf(session)
    if state == "Teleporting" then
        if outcome == "Unknown" then
            session.state = "Resolving"
            context.services.tasks.spawn(function()
                resolveTeleport(context, session, cancelled)
            end)
            return refuse("SaveUnknown")
        end
        reopenSession(context, session, "Teleporting")
        return refuse("SaveFailed")
    elseif state ~= "Ended" then
        -- A release was asked for meanwhile, by the game or by the shutdown: it has the record.
        return refuse(if context.closing then "Closing" else "Releasing")
    elseif session.endOutcome ~= "Saved" or session.releaseReason ~= "Saved" then
        -- Taken by another server, or handed over to one that asked for it.
        return refuse("NotOwned")
    elseif context.closing then
        return refuse("Closing")
    end

    local problem: string? = nil
    local sent = xpcall(send, function(raised: unknown)
        problem = debug.traceback(tostring(raised), 2)
    end)
    if sent then
        return { ok = true, value = nil }
    end
    local reloaded, reason = reloadSession(context, id, cancelled)
    if reloaded then
        return refuse("SendFailed", problem)
    end
    return refuse("ReloadFailed", `{reason or "?"}, after the teleport raised: {problem or "?"}`)
end

return teleportSession
