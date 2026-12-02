-- Puts a fixed record in place of a corrupt one (I4, design 32.4), for an admin who inspected the
-- quarantine copy (`readQuarantine`) and repaired it. Yields. Nil once the fixed record is in the
-- key, or the reason nothing was written:
--
--   1. `value` must load: a record of this library, not erased, that this build prepares as a
--      load would (`prepareLoad`). Otherwise `Invalid`, with why: a repair never writes a value
--      the next load would refuse.
--   2. One conditional write puts it in the key, and only while the key still holds a value a
--      load refuses as `Corrupt`: a record that loads, one refused for another reason (a newer
--      build's), an erased one or an absent key are left as they are (`Invalid`). The owner is
--      cleared and the epoch is the larger of both, never lower, so the next load takes the record
--      at once and no older session can save over it (P1).
--   3. The quarantine copy is removed, so a later corruption is copied again. A removal that fails
--      is warned about: the record is repaired all the same.
local KuraTypes = require("../../KuraTypes")
local NamingTypes = require("../naming/NamingTypes")
local RecordFormat = require("../record/RecordFormat")
local RecordTypes = require("../record/RecordTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local foldClock = require("../record/foldClock")
local kindOf = require("../naming/kindOf")
local nameQuarantine = require("../naming/nameQuarantine")
local nameRecord = require("../naming/nameRecord")
local ownerOf = require("../naming/ownerOf")
local prepareLoad = require("../slices/prepareLoad")
local readRecord = require("../record/readRecord")
local removeKey = require("./removeKey")
local safeCall = require("../../libraries/safeCall")
local subjectOf = require("../naming/subjectOf")
local writeRecord = require("../record/writeRecord")

-- The stamp of the fixed record, never an owner write (A20, design 29.5).
local function notOwner(written: RecordTypes.Written?): RecordTypes.Written?
    if written == nil then
        return nil
    end
    local stamp = table.clone(written)
    stamp.owner = false
    return stamp
end

-- The zones of the fixed record, with the zone `meta.clock` of the key when the key still reads as
-- a record: its count and its fold are newer than the fixed copy's (A20, A31).
local function withClock(zones: { [string]: unknown }, current: RecordTypes.Record?): { [string]: unknown }
    local clock = if current ~= nil then current.zones[RecordFormat.CLOCK_ZONE] else nil
    if clock == nil then
        return zones
    end
    local kept = table.clone(zones)
    kept[RecordFormat.CLOCK_ZONE] = clock
    return kept
end

local function repairCorruptRecord(
    context: SessionTypes.Context,
    id: KuraTypes.Id,
    value: unknown
): (KuraTypes.Reason?, string?)
    local services = context.services
    local isStudio = services.server.isStudio
    local kind: NamingTypes.RecordKind? = kindOf(id)
    local fixed, problem = readRecord(value)
    if fixed == nil then
        return "Invalid", `the value is not a record this build reads ({problem or "Corrupt"})`
    elseif fixed.meta.erased ~= nil then
        return "Invalid", "the value carries the erasure mark"
    end
    local prepared = prepareLoad(context.slices, fixed, isStudio, kind)
    if not prepared.ok then
        return "Invalid", `the value does not load ({prepared.reason or "Corrupt"}): {prepared.detail or ""}`
    end
    local good: RecordTypes.Record = fixed

    local name = nameRecord(context.naming, id, isStudio)
    local userId = ownerOf(subjectOf(id))
    local store = services.dataStores.get(name.store)
    local seen: { outcome: RecordsTypes.RepairSeen? } = { outcome = nil }
    context.budget.spend()
    local answer = callWithin(
        services.tasks.spawn,
        services.tasks.delay,
        services.tasks.resume,
        SessionFormat.CALL_TIMEOUT_SECONDS,
        function(): boolean
            store:UpdateAsync(name.key, function(stored, info)
                if stored == nil then
                    seen.outcome = "Absent"
                    return nil, nil, nil
                end
                local current, currentProblem = readRecord(foldClock(stored, info))
                local corrupt: boolean
                if current == nil then
                    corrupt = currentProblem ~= "NewerData"
                elseif current.meta.erased ~= nil then
                    corrupt = false
                else
                    local now = prepareLoad(context.slices, current, isStudio, kind)
                    corrupt = not now.ok and (now.reason == nil or now.reason == "Corrupt")
                end
                if not corrupt then
                    seen.outcome = "NotCorrupt"
                    return nil, nil, nil
                end
                local epoch = good.meta.owner.epoch
                if current ~= nil and current.meta.owner.epoch > epoch then
                    epoch = current.meta.owner.epoch
                end
                local restored: RecordTypes.Record = {
                    format = good.format,
                    data = good.data,
                    meta = {
                        owner = { sessionId = nil, epoch = epoch, renewCount = 0 },
                        lastSession = good.meta.lastSession,
                        release = nil,
                        versions = good.meta.versions,
                        serializers = good.meta.serializers,
                        written = notOwner(good.meta.written),
                        erased = nil,
                    },
                    zones = withClock(good.zones, current),
                }
                seen.outcome = "Repaired"
                local userIds, metadata = carryKeyInfo(info, userId)
                return writeRecord(restored), userIds, metadata
            end)
            return true
        end
    )
    local outcome: RecordsTypes.RepairSeen? = seen.outcome
    if answer.status ~= "returned" or outcome == nil then
        return "SaveFailed", "the write gave no answer: read the quarantine and the key before trying again"
    elseif outcome == "Absent" then
        return "Invalid", "the key holds nothing: there is no corrupt record to repair"
    elseif outcome == "NotCorrupt" then
        return "Invalid", "the key holds a value no load refuses as Corrupt: nothing was written"
    end
    services.report.count("records.repaired", 1)
    local unnamed, quarantine = safeCall(nameQuarantine, context.naming, id, isStudio)
    if unnamed == nil and quarantine ~= nil and not removeKey(context, quarantine) then
        services.report.warn(`the quarantine copy of {name.key} was not removed after its repair`)
    end
    return nil, nil
end

return repairCorruptRecord
