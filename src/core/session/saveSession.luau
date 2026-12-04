-- One write 2 of a session, from the snapshot to the outcome (design 6.2, 8): snapshot, send
-- (`sendSave`), resolve. Yields until the call answers or `seconds` passed.
--
-- The snapshot is taken here, when the call leaves, so everything changed with no wait in between
-- goes out in the same save (A1). The lease time is read before the call is sent and kept only if
-- this call committed (P2). A cancel that would end the session is first confirmed on a fresh
-- read, because the transform may have been given a cached value (design 6.5): when the fresh
-- read disagrees, nothing was written and the save counts as failed, to be tried again.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")
local SliceTypes = require("../slices/SliceTypes")
local announceCanMoveValue = require("./announceCanMoveValue")
local callGame = require("../../libraries/callGame")
local checkReplay = require("./checkReplay")
local collectSlices = require("./collectSlices")
local encodeSlices = require("../slices/encodeSlices")
local endSession = require("./endSession")
local logStep = require("../report/logStep")
local mergeZones = require("./mergeZones")
local nextBackoff = require("../../libraries/nextBackoff")
local readStamp = require("../../libraries/readStamp")
local reopenSession = require("./reopenSession")
local reportProblem = require("../report/reportProblem")
local resolveUnknown = require("./resolveUnknown")
local runSaveHooks = require("./runSaveHooks")
local scheduleSaves = require("./scheduleSaves")
local sendSave = require("./sendSave")
local settleReplay = require("./settleReplay")
local stampWritten = require("../record/stampWritten")
local startRelease = require("./startRelease")
local tellSaved = require("./tellSaved")

type Sent = SessionTypes.Sent

local function saveSession(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    kind: SessionTypes.SaveKind,
    seconds: number
): SessionTypes.SaveOutcome
    local services = context.services
    local clocks = services.clocks
    local release = kind == "release"
    -- The game's hooks before a save that keeps the session (A27); the release ran them when it
    -- was asked for, while the record was still held.
    if not release then
        runSaveHooks(context, session, false, nil)
    end
    if not session.finalCollected then
        local skipped = collectSlices(context, session, nil)
        if release then
            session.finalCollected = true
            session.uncollected = skipped
        end
    elseif #session.uncollected > 0 then
        -- A slice a plug-in reserved when the release was collected: this try calls its
        -- collectors if it is free now. Nothing calls them after the release.
        session.uncollected = collectSlices(context, session, session.uncollected)
    end
    checkReplay(context, session)
    session.revision += 1
    local revision = session.revision
    if release then
        session.releaseRevisions[revision] = true
    end
    -- The zones go out as memory has them now: each is replaced as a whole, never changed in
    -- place, so a copy of the table that holds them is their snapshot.
    local save: KuraTypes.SaveContext = {
        session = session.handle,
        revision = revision,
        releases = release,
        memory = table.clone(session.zones),
        written = false,
    }
    local plugins = table.clone(context.plugins)
    local sentAt = readStamp(clocks)
    local sent: Sent = { seen = nil, committed = false, outcome = "Failed" }
    -- The slices a confirmed save carries already are no change any more.
    local changed: { [string]: boolean } = {}
    for key, at in session.changed do
        if at >= session.savedRevision then
            changed[key] = true
        else
            session.changed[key] = nil
        end
    end
    -- The serializers are game code (A12): one that raises or yields fails this save, and is reported.
    -- A slice that did not change since the last confirmed write goes out in the stored form of
    -- that write: a renewal with nothing changed runs no serializer (E10). Each slice is written in the
    -- pair of versions the rollout gives it (design 30.5), and carries its numbers.
    local encodeFailure, encoded = callGame(context.detectYields, function(): SessionTypes.Encoded
        local stored, kept, failures = encodeSlices(context.slices, session.data, session.forms, session.held)
        return { stored = stored, forms = kept, failures = failures }
    end)
    local forms: { [string]: SliceTypes.StoredForm } = if encodeFailure == nil then encoded.forms else session.forms
    if encodeFailure == nil then
        -- What each write carries, for the share of writes that change nothing (docs/bench.md,
        -- "Empty renewals"): a release, a write with no changed slice (it only renews the lease),
        -- a periodic renewal that carries changes, or a save asked for (a move of value, a
        -- teleport, `saveAsync`) that carries changes. Changes the plug-ins made to their zones
        -- alone are not seen here.
        services.report.count(
            if release
                then "saves.release"
                elseif next(changed) == nil then "saves.empty"
                elseif kind == "renew" then "saves.changed"
                else "saves.asked",
            1
        )
        local slices = encoded.stored
        local versions: { [string]: number } = table.clone(session.versions)
        local serializers: { [string]: number } = table.clone(session.serializers)
        for key, form in encoded.forms do
            versions[key] = form.pair.version
            serializers[key] = form.pair.serializer
        end
        for _, failure in encoded.failures do
            -- The slice goes out in its newest pair: an older server refuses the record until a
            -- later save writes the older pair again.
            services.report.count(SliceFormat.COUNT_DOWN_FAILED, 1)
            services.report.warn(`the save of {session.name.key} wrote a slice in its newest pair: {failure}`)
        end
        sent = sendSave(context, session, {
            mergeZones = function(stored: { [string]: unknown }): { [string]: unknown }
                return mergeZones(plugins, save, stored)
            end,
            sessionId = session.sessionId,
            epoch = session.epoch,
            lease = context.times.lease,
            revision = revision,
            slices = slices,
            versions = versions,
            serializers = serializers,
            removed = session.removed,
            release = release,
            releaseRevisions = session.releaseRevisions,
            savedRevision = session.savedRevision,
            written = stampWritten(),
            owner = session.ownerWrites,
        }, forms, seconds)
    else
        sent.why = `its slices could not be encoded: {encodeFailure.traceback}`
    end
    if session.state == "Ended" then
        -- The session ended while the call was away: its answer changes nothing any more.
        return session.endOutcome
    end

    save.written = sent.committed
    local outcome: SessionTypes.SaveOutcome = sent.outcome
    session.lastSaveOutcome = outcome
    if outcome == "Saved" then
        session.savedAt = clocks.time()
    end
    settleReplay(session, outcome == "Saved" and sent.committed)
    local seen = sent.seen
    if seen ~= nil then
        resolveUnknown(context, session, seen, sent.committed)
    end
    if outcome == "Saved" then
        session.failures = 0
        if sent.committed then
            session.savedRevision = revision
            session.forms = forms
            session.savedZones = save.memory
            session.lastOutcome = "Saved"
            session.leaseStart = sentAt
        end
        local jitter = SessionFormat.RENEW_JITTER * services.random.next()
        session.due = { from = sentAt, after = context.times.renew * (1 - jitter) }
    elseif outcome ~= "NotOwned" then
        session.failures += 1
        session.lastOutcome = outcome
        if outcome == "Unknown" then
            table.insert(session.unresolved, revision)
        end
        local after = nextBackoff(
            SessionFormat.SAVE_RETRY_SECONDS,
            context.times.renew,
            session.failures,
            SessionFormat.SAVE_RETRY_JITTER,
            services.random.next()
        )
        if sent.throttle ~= nil then
            -- After a throttle code the retry waits as long as every write that can wait (E3).
            after = math.max(after, context.budget.waitFor("changed"))
        end
        session.due = { from = readStamp(clocks), after = after }
    end
    if context.debug then
        local step: ServiceTypes.LogStep = if release then "release" elseif kind == "renew" then "renew" else "save"
        logStep(context, step, session, {
            outcome = outcome,
            durations = { call = clocks.clock() - sentAt.clock },
        })
        if outcome == "Saved" and seen ~= nil and seen.requested then
            logStep(context, "releaseRequest", session, { outcome = "Received" })
        end
    end
    if (outcome == "Failed" or outcome == "Unknown") and session.failures == 1 then
        -- A throttle code says the game writes past its budget, which a person fixes otherwise; it
        -- may leave the outcome unknown (`classifyError`). Only the first failure of a streak is a
        -- problem: during an outage every held record fails at each retry, and one line a record
        -- says it; the next is told after a save of that record lands.
        local why = sent.why or "?"
        if sent.throttle ~= nil then
            reportProblem(
                context,
                "Throttled",
                session.id,
                `the save met a throttle code ({why}); Kura waits and tries again`,
                nil,
                nil
            )
        elseif outcome == "Failed" then
            reportProblem(context, "SaveFailed", session.id, `the save failed ({why}); Kura tries again`, nil, nil)
        else
            reportProblem(
                context,
                "SaveUnknown",
                session.id,
                `the save may have landed ({why}); the next write finds out`,
                nil,
                nil
            )
        end
    end
    context.signals.saved.fire(session.id, outcome, revision)

    -- The plug-ins hear of every write that ended, with the zones its last transform saw. When
    -- the write ends the session, they hear of it once the session is out of the tables.
    local function tell()
        tellSaved(context, session, outcome, if seen ~= nil then seen.zones else {}, save)
    end
    if outcome == "NotOwned" then
        endSession(context, session, if session.state == "Releasing" then "NotOwned" else "lost", "NotOwned", tell)
    elseif outcome == "Saved" and (release or (seen ~= nil and seen.releaseLanded)) then
        -- This write released the record, or found in the key the release of a teleport whose
        -- outcome was unknown (design 23.1): either way the session is over.
        endSession(
            context,
            session,
            if session.releaseReason == "Requested" then "Requested" else "Saved",
            "Saved",
            tell
        )
    else
        tell()
        if outcome == "Saved" then
            -- A write of the session committed after the unknown release of a teleport, which
            -- can therefore no longer land: the session is held again.
            reopenSession(context, session, "Resolving")
        end
        if outcome == "Saved" and seen ~= nil and seen.requested then
            -- Another server asked for the record: value stops moving now, then the save that
            -- releases.
            startRelease(context, session, "Requested")
        end
    end
    announceCanMoveValue(context, session)
    scheduleSaves(context, session)
    return outcome
end

return saveSession
