-- Write 1: take a record, ask its holder for it, or take it over (design 6.1). A pure function of
-- the stored value and of the call's input: nothing in it assumes the value is the latest, and it
-- is evaluated again at every run. Returns the record to write, or nil to write nothing, and what
-- it saw.
--
--   absent                                  a new record, epoch 1                   Acquired
--   not a record, erased, data refused      nothing                                 Refused
--   owner is this session                   nothing                                 Acquired, adopted
--   no owner                                owner mine, epoch + 1, request cleared  Acquired
--   the owner observed, and `due`           the same                                Acquired
--   another owner, no request for it        the record with a request               Waiting
--   another owner, request already there    nothing                                 Waiting
--   another owner, and no request to make   nothing                                 Waiting
--
-- The last row is the quiet load of a tool (`input.request` false): it never asks a holder for
-- its record, so a live server is never disturbed. Its takeover is the fifth row, decided here,
-- on the value this very write replaces: a holder that renewed since it was watched is not the
-- one observed, and nothing is written.
--
-- It changes `meta.owner`, `meta.release`, `meta.written` and, when it takes the record, the count
-- of sessions of the zone `meta.clock` (A31), never `data`: the prepared
-- data lives in memory and reaches the key with the first save, so a load can never put a
-- template over existing data (E5). A refusal comes before the lock (S3). The value it is given
-- was folded first (`foldClock`, A20): it tells the last owner write the session finds.
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local countSession = require("../record/countSession")
local createRecord = require("../record/createRecord")
local freshStart = require("./freshStart")
local readClock = require("../record/readClock")
local readRecord = require("../record/readRecord")
local readVisit = require("../record/readVisit")
local refuseAcquire = require("./refuseAcquire")

type Input = SessionTypes.AcquireInput

type Seen = SessionTypes.AcquireSeen

-- The record with another owner zone, release request, stamp and zones; every other field as it was.
local function with(
    record: RecordTypes.Record,
    owner: RecordTypes.Owner,
    release: RecordTypes.ReleaseRequest?,
    written: RecordTypes.Written,
    zones: { [string]: unknown }
): RecordTypes.Record
    return {
        format = record.format,
        data = record.data,
        meta = {
            owner = owner,
            lastSession = record.meta.lastSession,
            release = release,
            versions = record.meta.versions,
            serializers = record.meta.serializers,
            written = written,
            erased = record.meta.erased,
        },
        zones = zones,
    }
end

-- The session that takes the record, as the zone `meta.clock` keeps it (A31).
local function holderOf(input: Input): RecordTypes.ClockHolder
    return { session = input.sessionId, place = input.written.place, since = input.written.at }
end

-- The service's stamp of the last owner write before this acquisition (A20, design 29.5), as the
-- fold left it in the stored value: nil for a tool's quiet load, and when no owner write was ever
-- folded (a first session): never guessed.
local function lastOwnerWrite(input: Input, clock: RecordTypes.Clock?): number?
    if not input.request or clock == nil then
        return nil
    end
    return clock.ownerWrite
end

local function acquireTransform(input: Input, value: unknown): (RecordTypes.Record?, Seen)
    if value == nil then
        local created = createRecord(input.sessionId, input.written, input.lease)
        -- A new record has no slice to clear: under `freshOnJoin` it only names its visit.
        created = freshStart(input.fresh, created) or created
        local zones, sessions = countSession(created.zones, 0, input.request, holderOf(input))
        created.zones = zones
        local fresh = input.prepare(created)
        if not fresh.ok then
            return nil, refuseAcquire(fresh.reason or "Corrupt", fresh.detail)
        end
        return created,
            {
                outcome = "Acquired",
                adopted = false,
                epoch = 1,
                prepared = fresh,
                zones = zones,
                sessions = sessions,
                isNew = input.request and sessions == 1,
            }
    end
    local record, problem: RecordTypes.Problem? = readRecord(value)
    if record == nil then
        return nil, refuseAcquire(problem or "Corrupt", "the stored value is not a record of a known format")
    end
    local meta = record.meta
    if meta.erased ~= nil then
        return nil, refuseAcquire("Erased", nil)
    end
    local prepared = input.prepare(record)
    if not prepared.ok then
        return nil, refuseAcquire(prepared.reason or "Corrupt", prepared.detail)
    end

    local owner = meta.owner
    local holderId = owner.sessionId
    if holderId == input.sessionId then
        -- Write 1 of this very session landed already, and counted this session (E2).
        local clock = readClock(record.zones)
        local sessions = if clock ~= nil then clock.sessions else owner.epoch
        local adopted: Seen = {
            outcome = "Acquired",
            adopted = true,
            epoch = owner.epoch,
            prepared = prepared,
            zones = record.zones,
            sessions = sessions,
            isNew = input.request and sessions == 1,
            -- Write 1 of a profile names its visit with its own session id when it clears (design 35.4);
            -- a record it created had nothing to clear.
            cleared = sessions > 1
                and input.fresh ~= nil
                and input.fresh.by == "handoff"
                and readVisit(record.zones) == input.fresh.visit,
            -- The fold this very write 1 made.
            ownerWrite = lastOwnerWrite(input, clock),
        }
        return nil, adopted
    end
    local observed = input.observed
    local still = holderId ~= nil
        and observed ~= nil
        and observed.sessionId == holderId
        and observed.epoch == owner.epoch
        and observed.renewCount == owner.renewCount
    if holderId == nil or (input.due and still) then
        -- Under `freshOnJoin`, the record taken is cleared here, never one another server holds.
        local cleared = freshStart(input.fresh, record)
        if cleared ~= nil then
            record = cleared
            prepared = input.prepare(cleared)
            if not prepared.ok then
                return nil, refuseAcquire(prepared.reason or "Corrupt", prepared.detail)
            end
        end
        local mine: RecordTypes.Owner =
            { sessionId = input.sessionId, epoch = owner.epoch + 1, renewCount = 0, lease = input.lease }
        local zones, sessions = countSession(record.zones, owner.epoch, input.request, holderOf(input))
        local taken = with(record, mine, nil, input.written, zones)
        local took: Seen = {
            outcome = "Acquired",
            adopted = false,
            epoch = mine.epoch,
            prepared = prepared,
            zones = zones,
            sessions = sessions,
            isNew = input.request and sessions == 1,
            cleared = cleared ~= nil,
            ownerWrite = lastOwnerWrite(input, readClock(record.zones)),
        }
        return taken, took
    end

    local holder: SessionTypes.Holder =
        { sessionId = holderId, epoch = owner.epoch, renewCount = owner.renewCount, lease = owner.lease }
    local waiting: Seen = { outcome = "Waiting", adopted = false, holder = holder, epoch = owner.epoch }
    local release = meta.release
    if not input.request then
        return nil, waiting
    elseif release ~= nil and release.target == holderId and release.targetEpoch == owner.epoch then
        return nil, waiting
    end
    -- The request names the session it targets, so a late one never ends a later session.
    local request: RecordTypes.ReleaseRequest = { target = holderId, targetEpoch = owner.epoch, by = input.sessionId }
    return with(record, owner, request, input.written, record.zones), waiting
end

return acquireTransform
