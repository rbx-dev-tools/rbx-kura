-- The sweeper of a record nobody holds (design 11.3): reads the record and deposits the entries
-- of its outbox, for each target the lowest sequence number first and the next only once that
-- deposit is confirmed, stopping a target on the first that is not. Yields. It is what a tool
-- runs over a list of keys for the transfers whose source server crashed after the debit.
--
-- It cannot acknowledge and does not need to: the entries stay in the outbox, and the deposit the
-- next owner makes answers "already applied". A record a server holds is left to that server.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local NamingTypes = require("../../core/naming/NamingTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local attempt = require("../../libraries/attempt")
local deposit = require("./deposit")
local readDeliveries = require("./readDeliveries")
local readRecord = require("../../core/record/readRecord")
local sortedEntries = require("./sortedEntries")

export type Swept = {
    -- "Swept", or why nothing was done: "Unreadable" (the read failed), "Absent", "Corrupt",
    -- "NewerData", "Erased", "Held".
    outcome: string,
    -- Entries confirmed in their target's record, and entries left for a later pass.
    delivered: number,
    waiting: number,
}

local function sweepOutbox(
    services: ServiceTypes.Services,
    locate: (record: string) -> NamingTypes.Name?,
    limits: InboxTypes.Limits,
    place: NamingTypes.Name
): Swept
    local value: unknown = nil
    local unread = attempt(function()
        value = services.dataStores.getFresh(place.store, place.key)
    end)
    if unread ~= nil then
        return { outcome = "Unreadable", delivered = 0, waiting = 0 }
    elseif value == nil then
        return { outcome = "Absent", delivered = 0, waiting = 0 }
    end
    local record, problem = readRecord(value)
    if record == nil then
        return { outcome = problem or "Corrupt", delivered = 0, waiting = 0 }
    elseif record.meta.erased ~= nil then
        return { outcome = "Erased", delivered = 0, waiting = 0 }
    elseif record.meta.owner.sessionId ~= nil then
        return { outcome = "Held", delivered = 0, waiting = 0 }
    end

    local delivered, waiting = 0, 0
    local stopped: { [string]: boolean } = {}
    for _, entry in sortedEntries(readDeliveries(record.zones[InboxFormat.ZONE_OUTBOX]), true) do
        local target = locate(entry.to)
        if stopped[entry.to] or target == nil then
            waiting += 1
        elseif deposit(services, target, entry, limits) == "Delivered" then
            delivered += 1
        else
            stopped[entry.to] = true
            waiting += 1
        end
    end
    return { outcome = "Swept", delivered = delivered, waiting = waiting }
end

return sweepOutbox
