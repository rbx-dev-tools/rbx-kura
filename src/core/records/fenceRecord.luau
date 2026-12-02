-- Writes the erasure mark of X5 into a record nobody holds (N8, design 29.3): the step of a
-- deletion that fences every session that may still believe it holds the record. A session's
-- save then answers `NotOwned` and a load answers `Erased`, as for an erased record
-- (`acquireTransform`, `saveTransform`), before the key is removed. One conditional write: the
-- transform cancels on an absent key, on a value that is not a record, and on a record a session
-- holds, so the mark never lands under a live holder. Yields.
--
--   "Fenced"   the mark is in the key, or was already
--   "Absent"   the key holds nothing: there is nothing to fence or to remove
--   "Held"     a session holds the record: it must be released first
--   "Busy"     the record holds value on its way (`inFlight`): it must not go
--   "Failed"   the call failed or gave no answer in time; nothing is known
local NamingTypes = require("../naming/NamingTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local foldClock = require("../record/foldClock")
local inFlight = require("./inFlight")
local readRecord = require("../record/readRecord")
local writeRecord = require("../record/writeRecord")

local function fenceRecord(context: SessionTypes.Context, name: NamingTypes.Name, userId: number?): RecordsTypes.Fenced
    local services = context.services
    local store = services.dataStores.get(name.store)
    local seen: { outcome: RecordsTypes.Fenced? } = { outcome = nil }
    local now = services.clocks.time()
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
                local record = readRecord(foldClock(stored, info))
                if record == nil or record.meta.erased ~= nil then
                    -- Fenced already, or not a record of this library, which nobody can hold: it
                    -- is removed as it is.
                    seen.outcome = "Fenced"
                    return nil, nil, nil
                elseif record.meta.owner.sessionId ~= nil then
                    seen.outcome = "Held"
                    return nil, nil, nil
                elseif inFlight(record.zones) then
                    seen.outcome = "Busy"
                    return nil, nil, nil
                end
                seen.outcome = "Fenced"
                record.meta.erased = now
                -- Not an owner write (A20): a stamp copied from the stored value is not this write's.
                local written = record.meta.written
                if written ~= nil then
                    local stamp = table.clone(written)
                    stamp.owner = false
                    record.meta.written = stamp
                end
                local userIds, metadata = carryKeyInfo(info, userId)
                return writeRecord(record), userIds, metadata
            end)
            return true
        end
    )
    local outcome: RecordsTypes.Fenced? = seen.outcome
    if answer.status ~= "returned" or outcome == nil then
        return "Failed"
    end
    return outcome
end

return fenceRecord
