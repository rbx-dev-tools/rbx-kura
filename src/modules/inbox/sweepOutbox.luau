-- The sweeper of a record nobody holds (design 11.3): reads the record and deposits the entries
-- of its outbox, for each target the lowest sequence number first and the next only once that
-- deposit is confirmed, stopping a target on the first that is not. Yields. It is what a tool
-- runs over a list of records ("<kind>/<key>", found through `locate`) for the transfers whose
-- source server crashed after the debit.
--
-- The services are the engine's (`createRobloxServices`) unless `given`: a tool outside Roblox, or
-- a spec, hands its own.
--
-- It cannot acknowledge and does not need to: the entries stay in the outbox, and the deposit the
-- next owner makes answers "already applied". A record a server holds is left to that server.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local NamingTypes = require("../../core/naming/NamingTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local createRobloxServices = require("../../core/services/createRobloxServices")
local deposit = require("./deposit")
local readDeliveries = require("./readDeliveries")
local readRecord = require("../../core/record/readRecord")
local safeRun = require("../../libraries/safeRun")
local sortedEntries = require("./sortedEntries")

type Swept = InboxTypes.Swept

local function sweepOutbox(
    locate: (record: string) -> NamingTypes.Name?,
    limits: InboxTypes.Limits,
    source: string,
    given: ServiceTypes.Services?
): Swept
    local services: ServiceTypes.Services = given or createRobloxServices()
    local place = locate(source)
    if place == nil then
        return { outcome = "Absent", delivered = 0, waiting = 0 }
    end
    local value: unknown = nil
    local unread = safeRun(function()
        value = services.dataStores.getFresh(place.store, place.key)
    end)
    if unread ~= nil then
        return { outcome = "Unreadable", delivered = 0, waiting = 0 }
    elseif value == nil then
        return { outcome = "Absent", delivered = 0, waiting = 0 }
    end
    local record, problem = readRecord(value)
    if record == nil then
        return { outcome = if problem == "NewerData" then "NewerData" else "Corrupt", delivered = 0, waiting = 0 }
    elseif record.meta.erased ~= nil then
        return { outcome = "Erased", delivered = 0, waiting = 0 }
    elseif record.meta.owner.sessionId ~= nil then
        return { outcome = "Held", delivered = 0, waiting = 0 }
    end

    local delivered, waiting = 0, 0
    local stopped: { [string]: boolean } = {}
    for _, entry in sortedEntries(readDeliveries(record.zones[InboxFormat.ZONE_OUTBOX], source, true), true) do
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
