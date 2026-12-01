-- One write 2 of a session, from the snapshot to the outcome (design 6.2, 8): snapshot, send,
-- classify, resolve. Yields until the call answers or `seconds` passed.
--
-- The snapshot is taken here, when the call leaves, so everything changed with no wait in between
-- goes out in the same save (A1). The lease time is read before the call is sent and kept only if
-- this call committed (P2). A cancel that would end the session is first confirmed on a fresh
-- read, because the transform may have been given a cached value (design 6.5): when the fresh
-- read disagrees, nothing was written and the save counts as failed, to be tried again.
local BudgetTypes = require("../budget/BudgetTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local announceExits = require("./announceExits")
local callGame = require("../../libraries/callGame")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local checkReplay = require("./checkReplay")
local classifyError = require("./classifyError")
local classifyThrottle = require("../budget/classifyThrottle")
local collectSlices = require("./collectSlices")
local encodeSlices = require("../slices/encodeSlices")
local endSession = require("./endSession")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local isUnknownMigration = require("../slices/isUnknownMigration")
local logStep = require("../report/logStep")
local mergeZones = require("./mergeZones")
local nextBackoff = require("../../libraries/nextBackoff")
local readFresh = require("./readFresh")
local readStamp = require("../../libraries/readStamp")
local reopenSession = require("./reopenSession")
local resolveUnknown = require("./resolveUnknown")
local scheduleSaves = require("./scheduleSaves")
local settleReplay = require("./settleReplay")
local stampWritten = require("../record/stampWritten")
local startRelease = require("./startRelease")
local tellSaved = require("./tellSaved")
local writeRecord = require("../record/writeRecord")

-- `throttle` names the limit a throttle code told of, when the call raised with one (E3).
type Sent = {
    seen: SessionTypes.SaveSeen?,
    committed: boolean,
    outcome: SessionTypes.SaveOutcome,
    throttle: BudgetTypes.ThrottleLevel?,
}

-- Sends the write and says what became of it. `Failed` cannot have landed; `Unknown` may have.
-- What the codecs made of the live values: the stored slices, and the form of each to keep.
type Encoded = { stored: { [string]: unknown }, forms: { [string]: SliceTypes.StoredForm } }

local function send(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    input: SessionTypes.SaveInput,
    seconds: number
): Sent
    local services = context.services
    if context.freshReadBeforeWrite then
        local fresh = readFresh(context, session.name, seconds)
        if fresh ~= nil then
            local record, seen = context.transforms.save(input, fresh.value)
            if record == nil then
                -- Decided on the value the service holds: nothing to send.
                return { seen = seen, committed = false, outcome = seen.outcome }
            end
        end
    end
    local last: { seen: SessionTypes.SaveSeen? } = {}
    context.budget.spend()
    local function call(): boolean
        local value = session.store:UpdateAsync(session.name.key, function(stored, info)
            local record, seen = context.transforms.save(input, stored)
            last.seen = seen
            if record == nil then
                return nil, nil, nil
            end
            local userIds, metadata = carryKeyInfo(info, session.userId)
            return writeRecord(record), userIds, metadata
        end)
        return value ~= nil
    end
    local answer = callWithin(services.tasks.spawn, services.tasks.delay, services.tasks.resume, seconds, call)
    if answer.status == "raised" then
        local throttle: BudgetTypes.ThrottleLevel? = classifyThrottle(answer.message)
        if throttle ~= nil then
            context.budget.throttled(throttle)
        end
        return { seen = nil, committed = false, outcome = classifyError(answer.message), throttle = throttle }
    elseif answer.status == "timeout" then
        return { seen = nil, committed = false, outcome = "Unknown" }
    elseif answer.status ~= "returned" then
        return exhaustiveMatch(answer.status)
    end
    local seen = last.seen
    if seen == nil then
        -- A transform that throws cancels silently: nothing was written.
        services.report.warn(`the save of {session.name.key} was cancelled: its transform did not run to its end`)
        return { seen = nil, committed = false, outcome = "Failed" }
    end
    if answer.value or seen.outcome == "Saved" then
        return { seen = seen, committed = answer.value, outcome = "Saved" }
    end
    -- The cancel may only be an opinion about the cache: the same function on a fresh read decides.
    local fresh = readFresh(context, session.name, seconds)
    if fresh == nil then
        return { seen = nil, committed = false, outcome = "Failed" }
    end
    local record, confirmed = context.transforms.save(input, fresh.value)
    if record == nil and confirmed.outcome == "NotOwned" then
        if confirmed.lost then
            services.report.count("write.lost", 1)
        end
        return { seen = confirmed, committed = false, outcome = "NotOwned" }
    end
    return { seen = nil, committed = false, outcome = "Failed" }
end

local function saveSession(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    kind: SessionTypes.SaveKind,
    seconds: number
): SessionTypes.SaveOutcome
    local services = context.services
    local clocks = services.clocks
    local release = kind == "release"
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
    local save: PlayerDataTypes.SaveContext = {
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
    -- The codecs are game code (A12): one that raises or yields fails this save, and is reported.
    -- A slice that did not change since the last confirmed write goes out in the stored form of
    -- that write: a renewal with nothing changed runs no codec (E10).
    local encoded = callGame(context.detectYields, function(): Encoded
        local stored, kept = encodeSlices(context.slices, session.data, session.forms)
        return { stored = stored, forms = kept }
    end)
    local forms: { [string]: SliceTypes.StoredForm } = if encoded.ok then encoded.value.forms else session.forms
    if encoded.ok then
        local slices = encoded.value.stored
        sent = send(context, session, {
            mergeZones = function(stored: { [string]: unknown }): { [string]: unknown }
                return mergeZones(plugins, save, stored)
            end,
            sessionId = session.sessionId,
            epoch = session.epoch,
            revision = revision,
            slices = slices,
            changed = changed,
            migrations = session.migrations,
            isUnknownMigration = function(listed: string): boolean
                return isUnknownMigration(context.slices, listed)
            end,
            removed = session.removed,
            release = release,
            releaseRevisions = session.releaseRevisions,
            savedRevision = session.savedRevision,
            written = stampWritten(services),
        }, seconds)
    else
        services.report.warn(`the save of {session.name.key} could not encode its slices: {encoded.failure.traceback}`)
    end
    if session.state == "Ended" then
        -- The session ended while the call was away: its answer changes nothing any more.
        return session.endOutcome
    end

    save.written = sent.committed
    local outcome: SessionTypes.SaveOutcome = sent.outcome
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
            session.lastOutcome = "Saved"
            session.leaseStart = sentAt
        end
        local jitter = SessionFormat.RENEW_JITTER * services.random.next()
        session.due = { from = sentAt, after = SessionFormat.RENEW_PERIOD_SECONDS * (1 - jitter) }
    elseif outcome ~= "NotOwned" then
        session.failures += 1
        session.lastOutcome = outcome
        if outcome == "Unknown" then
            table.insert(session.unresolved, revision)
        end
        local after = nextBackoff(
            SessionFormat.SAVE_RETRY_SECONDS,
            SessionFormat.RENEW_PERIOD_SECONDS,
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
        endSession(context, session, session.releaseReason, "Saved", tell)
    else
        tell()
        if outcome == "Saved" then
            -- A write of the session committed after the unknown release of a teleport, which
            -- can therefore no longer land: the session is held again.
            reopenSession(context, session, "Resolving")
        end
        if outcome == "Saved" and seen ~= nil and seen.requested then
            -- Another server asked for the record: exits close now, then the save that releases.
            startRelease(context, session, "Requested")
        end
    end
    announceExits(context, session)
    scheduleSaves(context, session)
    return outcome
end

return saveSession
