-- Loads a record and takes its session (design 7.2, 7.6). Yields. Returns the held session, or
-- nil and the reason. Nothing is keyed by a Player: a session is found by the path of its record.
--
-- A load that finds this server still holding or releasing the same record (a quick return, a
-- departure not handled yet) releases that session and waits for it, instead of asking the key
-- who holds the record: the answer would be this server. A load that acquired the record after
-- its caller gave up, or after the shutdown began, releases it before it answers, and so does one
-- a plug-in refused (design 11.1): between the acquisition and `loaded`, every plug-in resolves
-- the load with the zones the record held.
--
-- A quiet load (`PlayerDataTypes.LoadMode`) disturbs nobody: it ends with "Held" when this server
-- has a session on the record, and never asks another server for it (`acquireRecord`).
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local acquireRecord = require("./acquireRecord")
local announceExits = require("./announceExits")
local attempt = require("../../libraries/attempt")
local createLane = require("../../libraries/createLane")
local createSession = require("./createSession")
local deepFreeze = require("../../libraries/deepFreeze")
local endSession = require("./endSession")
local releaseSession = require("./releaseSession")
local resolvePlugins = require("./resolvePlugins")
local saveSession = require("./saveSession")
local scheduleSaves = require("./scheduleSaves")
local startRelease = require("./startRelease")

type Lane = LibraryTypes.Lane<SessionTypes.SaveKind, SessionTypes.Answer>

-- A queued save and a release coalesce into the release.
local function merge(queued: SessionTypes.SaveKind, asked: SessionTypes.SaveKind): SessionTypes.SaveKind
    return if queued == "release" or asked == "release" then "release" else "save"
end

local function loadSession(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    cancelled: (() -> boolean)?,
    mode: PlayerDataTypes.LoadMode
): (SessionTypes.Session?, string?)
    local services = context.services
    if context.closing then
        return nil, "Closing"
    end
    local session = createSession(context, id)
    if mode == "quiet" and context.sessions[session.path] ~= nil then
        return nil, "Held"
    end

    -- One session per record on this server: the earlier one goes first.
    local waits = 0
    while true do
        local earlier = context.sessions[session.path]
        if earlier == nil then
            break
        elseif waits >= 2 then
            -- It did not end in time: its lock is left to the lease, this load asks the key.
            earlier.superseded = true
            context.sessions[session.path] = nil
            break
        end
        waits += 1
        earlier.superseded = true
        startRelease(context, earlier, "Saved")
        earlier.ended.awaitFor(services.tasks.delay, SessionFormat.REJOIN_WAIT_SECONDS)
    end
    context.sessions[session.path] = session

    local stopped = acquireRecord(context, session, cancelled, mode)
    if stopped ~= nil then
        endSession(context, session, stopped, "NotOwned")
        return nil, stopped
    end

    session.state = "Held"
    -- What the lane runs: the types of the lane come from this function and from `merge`.
    local function perform(kind: SessionTypes.SaveKind): SessionTypes.Answer
        if session.state == "Ended" then
            return { outcome = session.endOutcome }
        elseif kind == "release" or session.state == "Releasing" then
            return { outcome = releaseSession(context, session) }
        end
        return { outcome = saveSession(context, session, false, SessionFormat.CALL_TIMEOUT_SECONDS) }
    end
    local lane: Lane = createLane(services.tasks.spawn, context.raise, perform, merge)
    session.lane = lane
    if context.freezeValues then
        -- Each value is frozen, not the table that holds them: a change replaces a value.
        for _, value in session.data do
            deepFreeze(value)
        end
    end
    -- From here the plug-ins reach the session through its handle, and its lease is renewed:
    -- resolving the load may take them a while.
    context.acquired[session.sessionId] = session
    scheduleSaves(context, session)

    -- Why the record is of no use any more, asked before the plug-ins and again after them.
    local function tooLate(): string?
        if context.closing then
            return "Closing"
        elseif session.superseded or (cancelled ~= nil and cancelled()) then
            return "Cancelled"
        end
        return nil
    end
    local late = tooLate()
    if late == nil and not resolvePlugins(context, session, table.clone(session.zones)) then
        late = "Unresolved"
    end
    late = late or tooLate()
    if late ~= nil then
        -- Acquired too late to be of use, or refused by a plug-in: the record is given back
        -- before the load answers. A session that ended meanwhile has nothing to give back.
        local release = startRelease(context, session, "Saved")
        if release ~= nil then
            release.await()
        end
        return nil, late
    end

    context.held[id] = session
    context.signals.loaded.fire(id)
    announceExits(context, session)
    for _, bind in table.clone(context.binders) do
        local ok, cleanup = pcall(bind, id)
        if not ok then
            context.raise(tostring(cleanup))
        elseif cleanup ~= nil and session.state ~= "Ended" then
            table.insert(session.cleanups, cleanup)
        elseif cleanup ~= nil then
            -- The session ended while it was being bound: its cleanup runs now.
            local problem = attempt(cleanup)
            if problem ~= nil then
                context.raise(problem)
            end
        end
    end
    return session, nil
end

return loadSession
