-- What a deposit does to one stored value of the target's key (design 11.3, step 3). A pure
-- function: nothing in it assumes the value is the latest, so it is evaluated again at every run
-- of the transform and once more on a fresh read before a cancel is believed (design 6.5).
--
--   absent                                 a record with no owner and the entry   Added
--   not a record of a known format         nothing                                Corrupt
--   erased                                 nothing                                Erased
--   seq <= applied[source]                 nothing                                AlreadyApplied
--   the entry is in the inbox              nothing                                AlreadyThere
--   source forgotten, seq <= appliedFloor  nothing                                TooOld
--   a new source past appliedMaxPartners   nothing                                InboxFull
--   the inbox or the sender is at quota    nothing                                InboxFull
--   otherwise                              the record with the entry              Added
--
-- It changes `meta.inbox` and `meta.written` only, and never `renewCount`: a deposit is not a
-- sign of life from the holder (design 6.3). An entry is never removed here: only the owner's
-- write removes one, with its effect.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local entryKey = require("./entryKey")
local readCounters = require("./readCounters")
local readFloor = require("./readFloor")
local splitKey = require("./splitKey")
local storedDelivery = require("./storedDelivery")
local asTable = Kura.internal.asTable
local readRecord = Kura.internal.readRecord
local stampWritten = Kura.internal.stampWritten

local function decideDeposit(
    value: unknown,
    entry: InboxTypes.Delivery,
    limits: InboxTypes.Limits,
    -- The time of the deposit on this server, in seconds: what an old source is measured against.
    now: number
): (InboxTypes.DepositDecision, Kura.StoredRecord?)
    local key = entryKey(entry.from, entry.seq)
    local written = stampWritten()
    if value == nil then
        -- Nobody holds it and nobody ever did: epoch 0, which the first acquisition raises to 1.
        local created: Kura.StoredRecord = {
            format = Kura.internal.RECORD_FORMAT,
            data = {},
            meta = { owner = { epoch = 0, renewCount = 0 }, written = written },
            zones = { [InboxFormat.ZONE_INBOX] = { [key] = storedDelivery(entry) } },
        }
        return "Added", created
    end
    local record = readRecord(value)
    if record == nil then
        return "Corrupt", nil
    elseif record.meta.erased ~= nil then
        return "Erased", nil
    end
    local applied = readCounters(record.zones[InboxFormat.ZONE_APPLIED])
    local known = applied[entry.from]
    if known ~= nil and entry.seq <= known then
        return "AlreadyApplied", nil
    end

    local inbox: { [unknown]: unknown } = {}
    local total, fromSender = 0, 0
    local newSources: { [string]: boolean } = {}
    local stored: { [unknown]: unknown } = asTable(record.zones[InboxFormat.ZONE_INBOX]) or {}
    for storedKey, storedEntry in stored do
        if storedKey == key then
            return "AlreadyThere", nil
        end
        inbox[storedKey] = storedEntry
        total += 1
        local source = splitKey(storedKey)
        if source == entry.from then
            fromSender += 1
        elseif source ~= nil and applied[source] == nil then
            newSources[source] = true
        end
    end
    if known == nil then
        -- The target does not remember this source. At or below its floor, it may have applied
        -- this entry and forgotten it: it cannot tell, so it takes nothing (design 11.3).
        if entry.seq <= readFloor(record.zones[InboxFormat.ZONE_APPLIED_FLOOR]) then
            return "TooOld", nil
        end
        -- One more source to remember: refused while the sources remembered and recent, and
        -- those waiting in the inbox, reach the bound. The owner forgets the old ones.
        local recent = now * 1000 - limits.appliedKeepSeconds * 1000
        local remembered = 0
        for _, seq in applied do
            if seq >= recent then
                remembered += 1
            end
        end
        for _ in newSources do
            remembered += 1
        end
        if remembered >= limits.appliedMaxPartners then
            return "InboxFull", nil
        end
    end
    if total >= limits.inboxMaxEntries or fromSender >= limits.inboxMaxPerSender then
        return "InboxFull", nil
    end
    inbox[key] = storedDelivery(entry)

    local zones = table.clone(record.zones)
    zones[InboxFormat.ZONE_INBOX] = inbox
    local meta = record.meta
    local deposited: Kura.StoredRecord = {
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
