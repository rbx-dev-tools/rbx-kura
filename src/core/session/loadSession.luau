-- Loads a record and takes its session (design 7.2, 7.6). Yields. Returns the held session, or
-- nil, the reason and, when there is more to say, its detail. Nothing is keyed by a Player: a session is found by the path of its record.
--
-- A load that finds this server still holding or releasing the same record (a quick return, a
-- departure not handled yet) releases that session and waits for it, instead of asking the key
-- who holds the record: the answer would be this server. A load that acquired the record after
-- its caller gave up, or after the shutdown began, releases it before it answers, and so does one
-- a plug-in refused (design 11.1): between the acquisition and `loaded`, every plug-in resolves
-- the load with the zones the record held.
--
-- A quiet load (`KuraTypes.LoadMode`) disturbs nobody: it ends with "Held" when this server
-- has a session on the record, and never asks another server for it (`acquireRecord`).
local KuraTypes = require("../../KuraTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local acquireRecord = require("./acquireRecord")
local announceCanMoveValue = require("./announceCanMoveValue")
local answerLoadWaits = require("./answerLoadWaits")
local awaitWithin = require("./awaitWithin")
local callGame = require("../../libraries/callGame")
local createLane = require("../../libraries/createLane")
local createSession = require("./createSession")
local deepFreeze = require("../../libraries/deepFreeze")
local dropHandoff = require("./dropHandoff")
local endSession = require("./endSession")
local failureVerb = require("../../libraries/failureVerb")
local mergeSaveKinds = require("./mergeSaveKinds")
local releaseSession = require("./releaseSession")
local resolvePlugins = require("./resolvePlugins")
local safeRun = require("../../libraries/safeRun")
local saveSession = require("./saveSession")
local scheduleSaves = require("./scheduleSaves")
local sealOrRefuse = require("./sealOrRefuse")
local startRelease = require("./startRelease")

type Lane = LibraryTypes.Lane<SessionTypes.SaveKind, SessionTypes.Answer>

local function loadSession(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    cancelled: (() -> boolean)?,
    mode: KuraTypes.LoadMode
): (SessionTypes.Session?, KuraTypes.Reason?, string?)
    local services = context.services
    if context.closing then
        return nil, "Closing", nil
    elseif sealOrRefuse(context, `the first load, of {id}`) then
        return nil, "MigrationFailed", nil
    end
    local session = createSession(context, id)
    if mode == "quiet" and context.sessions[session.path] ~= nil then
        return nil, "Held", nil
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
        startRelease(context, earlier, "Replaced")
        earlier.ended.awaitForAsync(services.tasks.delay, SessionFormat.REJOIN_WAIT_SECONDS)
    end
    context.sessions[session.path] = session

    local stopped: KuraTypes.Reason?, detail: string? = acquireRecord(context, session, cancelled, mode)
    if stopped ~= nil then
        endSession(context, session, stopped, "NotOwned")
        return nil, stopped, detail
    end

    session.state = "Held"
    -- Taken, and not yet announced: the plug-ins resolve it, then `loaded` fires (A29).
    session.loadPhase = "Resolving"
    -- What the lane runs: the types of the lane come from this function and from `mergeSaveKinds`.
    local function perform(kind: SessionTypes.SaveKind): SessionTypes.Answer
        -- A save asked while a grant runs takes its snapshot once the grant is whole (T5).
        awaitWithin(context)
        if session.state == "Ended" or kind == "release" or session.state == "Releasing" then
            local outcome: SessionTypes.SaveOutcome = if session.state == "Ended"
                then session.endOutcome
                else releaseSession(context, session)
            if kind == "release" then
                -- A release asked for while the write of a teleport was away keeps the player
                -- here (A34). That write released the record with the mark of a teleport, and
                -- either ended the session itself or answered Unknown and was then found in the
                -- key by this release, which wrote nothing: either way the mark is still there.
                if outcome == "Saved" then
                    dropHandoff(context, session)
                end
                -- The call that serves the release (`startRelease`) is over.
                context.trailing -= 1
            end
            return { outcome = outcome }
        end
        -- A teleport saves and releases in one try: it is cancelled when that write does not land.
        -- One that was cancelled before its turn is a save like any other.
        local sent: SessionTypes.SaveKind = kind
        if kind == "teleport" then
            sent = if session.state == "Teleporting" then "release" else "save"
        end
        return { outcome = saveSession(context, session, sent, SessionFormat.CALL_TIMEOUT_SECONDS) }
    end
    local lane: Lane = createLane(services.tasks.spawn, services.tasks.resume, perform, mergeSaveKinds)
    session.lane = lane
    -- Each value is frozen, not the table that holds them: a change replaces a value. A slice whose
    -- freeze a live game turned off keeps its value unfrozen (A10).
    local replays = false
    for key, value in session.data do
        local entry = context.slices.slices[key]
        if entry == nil or entry.freezeValues then
            deepFreeze(value)
        end
        replays = replays or (entry ~= nil and entry.replayCheck)
    end
    if replays then
        -- The replay check starts from the values as loaded (design 20.2).
        session.replay = { base = table.clone(session.data), entries = {}, overflowed = false, cut = nil }
    end
    -- From here the plug-ins reach the session through its handle, and its lease is renewed:
    -- resolving the load may take them a while.
    context.acquired[session.sessionId] = session
    scheduleSaves(context, session)

    -- Why the record is of no use any more, asked before the plug-ins and again after them.
    local function tooLate(): KuraTypes.Reason?
        if context.closing then
            return "Closing"
        elseif session.superseded or (cancelled ~= nil and cancelled()) then
            return "Cancelled"
        end
        return nil
    end
    -- The reason to give the record back: too late, or refused by a plug-in.
    local function lateReason(): KuraTypes.Reason?
        local early: KuraTypes.Reason? = tooLate()
        if early ~= nil then
            return early
        elseif not resolvePlugins(context, session, table.clone(session.zones)) then
            return "Unresolved"
        end
        return tooLate()
    end
    local late: KuraTypes.Reason? = lateReason()
    if late ~= nil then
        -- Acquired too late to be of use, or refused by a plug-in: the record is given back
        -- before the load answers. A session that ended meanwhile has nothing to give back.
        local release = startRelease(context, session, "LoadStopped")
        if release ~= nil then
            release.awaitAsync()
        end
        return nil, late, nil
    end

    context.held[id] = session
    context.signals.loaded.fire(id, session.isNew, session.sessions)
    announceCanMoveValue(context, session)
    for _, bind in table.clone(context.binders) do
        -- Game code (A12): a binder that yields is reported and stopped there.
        local failure, cleanup = callGame(context.detectYields, bind, id)
        if failure ~= nil then
            context.raise(`a binder of observe {failureVerb(failure.kind)}: {failure.traceback}`)
        elseif cleanup ~= nil and session.state ~= "Ended" then
            table.insert(session.cleanups, cleanup)
        elseif cleanup ~= nil then
            -- The session ended while it was being bound: its cleanup runs now.
            local cleanupFailure = safeRun(cleanup)
            if cleanupFailure ~= nil then
                context.raise(cleanupFailure.traceback)
            end
        end
    end
    if context.held[id] == session then
        -- The callers of `waitForLoadAsync` (A23), once every binder ran.
        answerLoadWaits(context, id, { ok = true, value = session.handle }, nil)
    end
    return session, nil, nil
end

return loadSession
