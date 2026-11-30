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
--
-- It changes `meta.owner`, `meta.release` and `meta.written` only, never `data`: the prepared
-- data lives in memory and reaches the key with the first save, so a load can never put a
-- template over existing data (E5). A refusal comes before the lock (S3).
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local createRecord = require("../record/createRecord")
local readRecord = require("../record/readRecord")

export type Input = {
    -- Made before the first call and kept for every retry.
    sessionId: string,
    -- The holder watched so far, and whether it stayed still long enough (design 7.5).
    observed: SessionTypes.Holder?,
    due: boolean,
    written: RecordTypes.Written,
    prepare: (record: RecordTypes.Record) -> SliceTypes.Prepared,
}

export type Seen = {
    outcome: "Acquired" | "Waiting" | "Refused",
    -- Why, when refused.
    reason: string?,
    detail: string?,
    -- An earlier attempt had landed: the session starts with no lease (design 7.3).
    adopted: boolean,
    -- The holder to watch, when waiting.
    holder: SessionTypes.Holder?,
    epoch: number,
    prepared: SliceTypes.Prepared?,
    -- The zones of the record this session now holds: what the memory of its plug-ins starts as.
    zones: { [string]: unknown }?,
}

local function refused(reason: string, detail: string?): Seen
    return { outcome = "Refused", reason = reason, detail = detail, adopted = false, epoch = 0 }
end

-- The record with another owner zone, release request and stamp; every other field as it was.
local function with(
    record: RecordTypes.Record,
    owner: RecordTypes.Owner,
    release: RecordTypes.ReleaseRequest?,
    written: RecordTypes.Written
): RecordTypes.Record
    return {
        format = record.format,
        data = record.data,
        meta = {
            owner = owner,
            lastSession = record.meta.lastSession,
            release = release,
            migrations = record.meta.migrations,
            written = written,
            erased = record.meta.erased,
        },
        zones = record.zones,
    }
end

local function acquireTransform(input: Input, value: unknown): (RecordTypes.Record?, Seen)
    if value == nil then
        local created = createRecord(input.sessionId, input.written)
        local fresh = input.prepare(created)
        if not fresh.ok then
            return nil, refused(fresh.reason or "Corrupt", fresh.detail)
        end
        return created, { outcome = "Acquired", adopted = false, epoch = 1, prepared = fresh, zones = created.zones }
    end
    local record, problem = readRecord(value)
    if record == nil then
        return nil, refused(problem or "Corrupt", "the stored value is not a record of a known format")
    end
    local meta = record.meta
    if meta.erased ~= nil then
        return nil, refused("Erased", nil)
    end
    local prepared = input.prepare(record)
    if not prepared.ok then
        return nil, refused(prepared.reason or "Corrupt", prepared.detail)
    end

    local owner = meta.owner
    local holderId = owner.sessionId
    if holderId == input.sessionId then
        local adopted: Seen =
            { outcome = "Acquired", adopted = true, epoch = owner.epoch, prepared = prepared, zones = record.zones }
        return nil, adopted
    end
    local observed = input.observed
    local still = holderId ~= nil
        and observed ~= nil
        and observed.sessionId == holderId
        and observed.epoch == owner.epoch
        and observed.renewCount == owner.renewCount
    if holderId == nil or (input.due and still) then
        local mine: RecordTypes.Owner = { sessionId = input.sessionId, epoch = owner.epoch + 1, renewCount = 0 }
        local taken = with(record, mine, nil, input.written)
        local took: Seen =
            { outcome = "Acquired", adopted = false, epoch = mine.epoch, prepared = prepared, zones = record.zones }
        return taken, took
    end

    local holder: SessionTypes.Holder = { sessionId = holderId, epoch = owner.epoch, renewCount = owner.renewCount }
    local waiting: Seen = { outcome = "Waiting", adopted = false, holder = holder, epoch = owner.epoch }
    local release = meta.release
    if release ~= nil and release.target == holderId and release.targetEpoch == owner.epoch then
        return nil, waiting
    end
    -- The request names the session it targets, so a late one never ends a later session.
    local request: RecordTypes.ReleaseRequest = { target = holderId, targetEpoch = owner.epoch, by = input.sessionId }
    return with(record, owner, request, input.written), waiting
end

return acquireTransform
