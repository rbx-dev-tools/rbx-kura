-- What a deposit does to one stored value of the target's key (design 11.3, step 3). A pure
-- function: nothing in it assumes the value is the latest, so it is evaluated again at every run
-- of the transform and once more on a fresh read before a cancel is believed (design 6.5).
--
--   absent                                 a record with no owner and the entry   Added
--   not a record of a known format         nothing                                Corrupt
--   erased                                 nothing                                Erased
--   seq <= applied[source]                 nothing                                AlreadyApplied
--   the entry is in the inbox              nothing                                AlreadyThere
--   the inbox or the sender is at quota    nothing                                InboxFull
--   otherwise                              the record with the entry              Added
--
-- It changes `meta.inbox` and `meta.written` only, and never `renewCount`: a deposit is not a
-- sign of life from the holder (design 6.3). An entry is never removed here: only the owner's
-- write removes one, with its effect.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local RecordFormat = require("../../core/record/RecordFormat")
local RecordTypes = require("../../core/record/RecordTypes")
local asTable = require("../../libraries/asTable")
local entryKey = require("./entryKey")
local readCounters = require("./readCounters")
local readDelivery = require("./readDelivery")
local readRecord = require("../../core/record/readRecord")

local function decideDeposit(
    value: unknown,
    entry: InboxTypes.Delivery,
    limits: InboxTypes.Limits,
    written: RecordTypes.Written
): (InboxTypes.DepositDecision, RecordTypes.Record?)
    local key = entryKey(entry.from, entry.seq)
    if value == nil then
        -- Nobody holds it and nobody ever did: epoch 0, which the first acquisition raises to 1.
        local created: RecordTypes.Record = {
            format = RecordFormat.FORMAT,
            data = {},
            meta = { owner = { epoch = 0, renewCount = 0 }, written = written },
            zones = { [InboxFormat.ZONE_INBOX] = { [key] = entry } },
        }
        return "Added", created
    end
    local record = readRecord(value)
    if record == nil then
        return "Corrupt", nil
    elseif record.meta.erased ~= nil then
        return "Erased", nil
    end
    local applied = readCounters(record.zones[InboxFormat.ZONE_APPLIED])[entry.from] or 0
    if entry.seq <= applied then
        return "AlreadyApplied", nil
    end

    local inbox: { [unknown]: unknown } = {}
    local total, fromSender = 0, 0
    local stored: { [unknown]: unknown } = asTable(record.zones[InboxFormat.ZONE_INBOX]) or {}
    for storedKey, storedEntry in stored do
        if storedKey == key then
            return "AlreadyThere", nil
        end
        inbox[storedKey] = storedEntry
        total += 1
        local delivery = readDelivery(storedEntry)
        if delivery ~= nil and delivery.from == entry.from then
            fromSender += 1
        end
    end
    if total >= limits.inboxMaxEntries or fromSender >= limits.inboxMaxPerSender then
        return "InboxFull", nil
    end
    inbox[key] = entry

    local zones = table.clone(record.zones)
    zones[InboxFormat.ZONE_INBOX] = inbox
    local meta = record.meta
    local deposited: RecordTypes.Record = {
        format = record.format,
        data = record.data,
        meta = {
            owner = meta.owner,
            lastSession = meta.lastSession,
            release = meta.release,
            versions = meta.versions,
            serializers = meta.serializers,
            written = written,
            erased = nil,
        },
        zones = zones,
    }
    return "Added", deposited
end

return decideDeposit
