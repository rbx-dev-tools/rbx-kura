-- Write 1 of the stand-in: take a free record, adopt one an earlier try took, or take over a
-- holder that stayed still (design 6.1, without the release request). Pure. It changes the owner
-- and the stamp only, never the data.
local RecordFormat = require("../../src/core/record/RecordFormat")
local RecordTypes = require("../../src/core/record/RecordTypes")
local readRecord = require("../../src/core/record/readRecord")

export type Holder = { sessionId: string, epoch: number, renewCount: number }

export type Seen = {
    outcome: "Acquired" | "Waiting" | "Refused",
    -- The record this session holds when acquired, as the key has it.
    record: RecordTypes.Record?,
    adopted: boolean,
    holder: Holder?,
}

local function standinAcquire(
    sessionId: string,
    observed: Holder?,
    due: boolean,
    written: RecordTypes.Written,
    value: unknown
): (RecordTypes.Record?, Seen)
    if value == nil then
        local created: RecordTypes.Record = {
            format = RecordFormat.FORMAT,
            data = {},
            meta = { owner = { sessionId = sessionId, epoch = 1, renewCount = 0 }, migrations = {}, written = written },
            zones = {},
        }
        return created, { outcome = "Acquired", record = created, adopted = false }
    end
    local record = readRecord(value)
    if record == nil or record.meta.erased ~= nil then
        return nil, { outcome = "Refused", adopted = false }
    end
    local owner = record.meta.owner
    local holderId = owner.sessionId
    if holderId == sessionId then
        return nil, { outcome = "Acquired", record = record, adopted = true }
    end
    local still = holderId ~= nil
        and observed ~= nil
        and observed.sessionId == holderId
        and observed.epoch == owner.epoch
        and observed.renewCount == owner.renewCount
    if holderId ~= nil and not (due and still) then
        local holder: Holder = { sessionId = holderId, epoch = owner.epoch, renewCount = owner.renewCount }
        return nil, { outcome = "Waiting", adopted = false, holder = holder }
    end
    local taken: RecordTypes.Record = {
        format = record.format,
        data = record.data,
        meta = {
            owner = { sessionId = sessionId, epoch = owner.epoch + 1, renewCount = 0 },
            lastSession = record.meta.lastSession,
            migrations = record.meta.migrations,
            written = written,
        },
        zones = record.zones,
    }
    return taken, { outcome = "Acquired", record = taken, adopted = false }
end

return standinAcquire
