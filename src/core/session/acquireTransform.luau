-- Write 1: take a record, ask its holder for it, or take it over (design 6.1). A pure function of
-- the stored value and of the call's input: nothing in it assumes the value is the latest, and it
-- is evaluated again at every run. Returns the record to write, or nil to write nothing, and what
-- it saw.
--
--   absent, and absent at the read          a new record, epoch 1                   Acquired
--   not a record, erased, data refused      nothing                                 Refused
--   owner is this session                   nothing                                 Acquired, adopted
--   no owner, the epoch of the read         owner mine, epoch + 1, request cleared  Acquired
--   the owner observed, and `due`           the same                                Acquired
--   no owner, or absent, in another epoch   nothing                                 Waiting, no holder
--   another owner, no request for it        the record with a request               Waiting
--   another owner, request already there    nothing                                 Waiting
--   another owner, and no request to make   nothing                                 Waiting
--
-- A record is taken only in the epoch of the fresh read the write was decided on (`input.basis`).
-- A call that raised may still land long after (a timeout of `callWithin`, the platform's "raise
-- and land later"), when the load has moved on: taken again by its own retry and released, or by
-- another server. Without the rule that copy would find the record free and take it for a session
-- that has already ended: a lock nobody holds, until its lease runs out (story `lateAcquire`).
-- The epoch never goes down, so a key in another epoch is a key that moved since the read; the
-- next turn of the load reads it again.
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
local readClock = require("../record/readClock")
local readRecord = require("../record/readRecord")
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
    return { session = input.sessionId, place = input.place, since = input.at }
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
    if value == nil and input.basis ~= 0 then
        -- The key was removed since the read (an erasure): nothing is created for this load.
        return nil, { outcome = "Waiting", adopted = false, epoch = 0 }
    elseif value == nil then
        local created = createRecord(input.sessionId, input.written, input.lease)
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
    local current = owner.epoch == input.basis
    if current and (holderId == nil or (input.due and still)) then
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
            ownerWrite = lastOwnerWrite(input, readClock(record.zones)),
        }
        return taken, took
    elseif holderId == nil then
        -- Free, but in another epoch than the read: taken and given back since (a late copy).
        return nil, { outcome = "Waiting", adopted = false, epoch = owner.epoch }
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
