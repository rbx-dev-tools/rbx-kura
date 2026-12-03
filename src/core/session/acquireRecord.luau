-- The load loop of a session (design 7.5): polls the record with fresh reads, and calls write 1
-- only when a read shows something to write: a free record, a missing request, or a takeover that
-- is due. Yields until the record is acquired or the load stops. Returns nil when acquired, with
-- the session filled, or the reason it stopped: "Closing", "Cancelled", "Timeout", or a refusal
-- of the record ("Corrupt", "NewerData", "MissingField", "MigrationFailed", "Erased").
-- A record refused as "Corrupt" goes to quarantine first (`quarantineRecord`, I4).
--
-- Every decision that ends the load is taken on a fresh read (design 6.5): a write 1 that cancels
-- without waiting may have looked at a cached value, so the loop reads again before it believes
-- it. A call that fails is never read as "held": it is tried again, and no takeover follows from
-- an error. The one exception is Studio without access to the data stores (A18): no retry can
-- succeed, so the load stops at once with "ReadFailed" and the cause as its detail. The observation of a holder starts again whenever any of its three fields changed,
-- and its clock is read after the read returned (P3).
--
-- A quiet load (`KuraTypes.LoadMode`) asks nothing of a holder: it watches it, takes the
-- record over when the holder stayed still long enough, by the same conditional write 1, and
-- stops with "Held" as soon as the holder moved. It writes nothing else to a key it does not
-- take.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local announceCleared = require("./announceCleared")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local foldClock = require("../record/foldClock")
local freshRule = require("./freshRule")
local kindOf = require("../naming/kindOf")
local logStep = require("../report/logStep")
local nextBackoff = require("../../libraries/nextBackoff")
local observedLease = require("./observedLease")
local prepareLoad = require("../slices/prepareLoad")
local quarantineRecord = require("./quarantineRecord")
local readFresh = require("./readFresh")
local readKeyFacts = require("../record/readKeyFacts")
local readStamp = require("../../libraries/readStamp")
local reportMissingField = require("./reportMissingField")
local stampWritten = require("../record/stampWritten")
local takeoverDue = require("./takeoverDue")
local tellCall = require("../health/tellCall")
local writeRecord = require("../record/writeRecord")

local function sameHolder(a: SessionTypes.Holder, b: SessionTypes.Holder): boolean
    return a.sessionId == b.sessionId and a.epoch == b.epoch and a.renewCount == b.renewCount
end

local function acquireRecord(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    cancelled: (() -> boolean)?,
    mode: KuraTypes.LoadMode
): (KuraTypes.Reason?, string?)
    local services = context.services
    local clocks, tasks = services.clocks, services.tasks
    local started = readStamp(clocks)
    local observation: SessionTypes.Observation? = nil
    local failures, polls = 0, 0
    -- Decided once, before the first read: the visit a slot follows is the profile's at this moment.
    local clearing = freshRule(context, session, mode)

    local function retry()
        failures += 1
        tasks.wait(
            nextBackoff(
                SessionFormat.LOAD_RETRY_SECONDS,
                SessionFormat.LOAD_RETRY_LAST_SECONDS,
                failures,
                SessionFormat.LOAD_RETRY_JITTER,
                services.random.next()
            )
        )
    end

    while true do
        if context.closing then
            return "Closing", nil
        elseif session.superseded or (cancelled ~= nil and cancelled()) then
            return "Cancelled", nil
        elseif
            clocks.clock() - started.clock
            >= math.max(
                context.times.loadTimeout,
                observedLease(context.times.lease, if observation then observation.holder else nil)
                    + SessionFormat.LOAD_TIMEOUT_BEYOND_LEASE_SECONDS
            )
        then
            return "Timeout", nil
        end
        local input: SessionTypes.AcquireInput = {
            sessionId = session.sessionId,
            lease = context.times.lease,
            observed = if observation then observation.holder else nil,
            due = observation ~= nil and takeoverDue(observation, clocks, context.times.lease),
            request = mode ~= "quiet",
            written = stampWritten(),
            place = services.server.placeId,
            at = services.clocks.time(),
            prepare = function(record)
                return prepareLoad(context.slices, record, kindOf(session.id))
            end,
            fresh = clearing,
        }
        local fresh, problem = readFresh(context, session.name, SessionFormat.CALL_TIMEOUT_SECONDS)
        if fresh == nil then
            local cause = if problem ~= nil then context.noAccess(problem) else nil
            if cause ~= nil then
                return "ReadFailed", cause
            end
            retry()
            continue
        elseif context.closing then
            -- The shutdown began while the read was away: nothing more is sent.
            return "Closing", nil
        end
        local record, seen = context.transforms.acquire(input, foldClock(fresh.value, fresh.info))
        local keyInfo: ServiceTypes.KeyInfo? = nil
        local committed = false
        local sentAt = readStamp(clocks)
        if record ~= nil then
            local last: { seen: SessionTypes.AcquireSeen?, info: ServiceTypes.KeyInfo? } = {}
            context.budget.spend()
            local function call(): boolean
                local value, written = session.store:UpdateAsync(session.name.key, function(stored, info)
                    local new, saw = context.transforms.acquire(input, foldClock(stored, info))
                    last.seen = saw
                    if new == nil then
                        return nil, nil, nil
                    end
                    local userIds, metadata = carryKeyInfo(info, session.userId)
                    return writeRecord(new), userIds, metadata
                end)
                last.info = written
                return value ~= nil
            end
            local answer = callWithin(tasks.spawn, tasks.delay, tasks.resume, SessionFormat.CALL_TIMEOUT_SECONDS, call)
            tellCall(context, answer)
            local saw = last.seen
            if answer.status == "raised" then
                local cause = context.noAccess(answer.failure.message)
                if cause ~= nil then
                    return "ReadFailed", cause
                end
            end
            if answer.status ~= "returned" or saw == nil then
                -- It may have landed: the next turn carries the same session id and finds out.
                retry()
                continue
            end
            committed = answer.value
            if committed then
                keyInfo = last.info
            end
            if not committed and saw.outcome ~= "Waiting" then
                -- A cancel that ends the load or adopts the record: the fresh read of the next
                -- turn decides, not a value that may come from the cache.
                continue
            end
            seen = saw
            if committed and saw.outcome == "Waiting" then
                logStep(context, "releaseRequest", session, { outcome = "Sent" })
            end
        end

        local prepared = seen.prepared
        if seen.outcome == "Refused" then
            if seen.reason == "MissingField" then
                reportMissingField(context, session.name.key, seen.detail or "")
            elseif seen.detail ~= nil then
                services.report.warn(`the load of {session.name.key} is refused ({seen.reason}): {seen.detail}`)
            end
            logStep(context, "acquire", session, { outcome = seen.reason or "Corrupt" })
            if seen.reason == nil or seen.reason == "Corrupt" then
                -- Decided on this fresh read: a refusal inside write 1 cancels and reads again.
                quarantineRecord(context, session, fresh, seen.detail or "the stored value is not a record")
            end
            -- The answer names the slice and the path for "MissingField" alone.
            return seen.reason or "Corrupt", if seen.reason == "MissingField" then seen.detail else nil
        elseif seen.outcome == "Acquired" and prepared ~= nil then
            session.epoch = seen.epoch
            session.sessions = seen.sessions or 0
            session.isNew = seen.isNew == true
            session.cleared = seen.cleared == true
            if session.cleared then
                announceCleared(context, session)
            end
            -- The key info of write 1, or of the read the record was taken on with no write.
            session.keyFacts = readKeyFacts(keyInfo or fresh.info)
            -- A20 (design 29.5): the stamp of the write that took the record, or of the read an
            -- adopted record was found on, and the last owner write the fold found before it.
            -- The unlocked mode makes no acquiring write and no owner write: it tells none.
            local facts = session.keyFacts
            session.ownerWrites = mode ~= "quiet" and context.mode == "session"
            session.loaded = if session.ownerWrites and facts ~= nil then facts.updated else nil
            session.ownerWrite = if session.ownerWrites then seen.ownerWrite else nil
            session.data = prepared.data
            session.versions = prepared.versions
            session.serializers = prepared.serializers
            session.held = prepared.held
            -- A slice the steps reshaped is a change: the unlocked mode writes it with its first save.
            for _, key in prepared.migrated do
                session.changed[key] = 0
            end
            session.removed = prepared.removed
            -- A copy of the table, not of the zones: a zone is replaced, never changed in place.
            session.zones = table.clone(seen.zones or {})
            if committed then
                -- Read before the call that took the record was sent.
                session.leaseStart = sentAt
                session.lastOutcome = "Saved"
            end
            -- An adopted record earns its lease with a save at once; an unlocked one has none to earn.
            local earned = committed or context.mode == "unlocked"
            session.due = { from = sentAt, after = if earned then context.times.renew else 0 }
            if context.debug then
                logStep(context, if input.due and committed then "takeover" else "acquire", session, {
                    outcome = if seen.adopted then "Adopted" elseif committed then "Acquired" else "Read",
                    durations = { load = clocks.clock() - started.clock },
                })
            end
            return nil, nil
        end
        local holder = seen.holder
        if holder ~= nil and (observation == nil or not sameHolder(observation.holder, holder)) then
            if mode == "quiet" and observation ~= nil then
                -- It renewed, or another server took the record: somebody lives there.
                return "Held", nil
            end
            observation = { holder = holder, since = readStamp(clocks) }
        end
        -- What `store.state` tells of this load (A29): another server holds the record, or
        -- nothing answered yet.
        session.loadPhase = if holder ~= nil then "Waiting" else "Reading"
        polls += 1
        tasks.wait(SessionFormat.LOAD_POLL_SECONDS[polls] or SessionFormat.LOAD_POLL_LAST_SECONDS)
    end
end

return acquireRecord
