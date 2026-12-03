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
local Kura = require("./roblox_packages/Kura")
local budgetIsLow = require("./budgetIsLow")
local countSweepWrites = require("./countSweepWrites")
local deposit = require("./deposit")
local readDeliveries = require("./readDeliveries")
local sortedEntries = require("./sortedEntries")
local createRobloxServices = Kura.createRobloxServices
local readRecord = Kura.internal.readRecord
local safeRun = Kura.internal.safeRun

type Swept = InboxTypes.Swept

local function sweepOutboxAsync(
    locate: (record: string) -> Kura.Name?,
    limits: InboxTypes.Limits,
    source: string,
    given: Kura.Services?
): Swept
    -- Its deposits count against the window of the server (E3): a tool on a game server draws on
    -- the budget its saves draw on.
    local services: Kura.Services = countSweepWrites(given or createRobloxServices())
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
        elseif budgetIsLow(services) then
            -- A write that can wait (E3): left for the next sweep while the budget is low.
            stopped[entry.to] = true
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

return sweepOutboxAsync
