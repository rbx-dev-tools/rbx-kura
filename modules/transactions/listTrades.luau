-- What the key holds of a record's trades, for a tool: the outcomes it keeps, the oldest first,
-- and the trade in the middle, if one is. Yields: one fresh read, never the cache of this server,
-- so a tool sees what the owner wrote last, wherever the record is held. Nothing is written.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local readZone = require("./readZone")
local readRecord = Kura.internal.readRecord
local safeRun = Kura.internal.safeRun

local function listTrades(services: Kura.Services, place: Kura.Name): Kura.Result<TransactionTypes.TradesView>
    local value: unknown = nil
    local failure = safeRun(function()
        value = services.dataStores.getFresh(place.store, place.key)
    end)
    if failure ~= nil then
        return { ok = false, reason = "ReadFailed", detail = failure }
    elseif value == nil then
        return { ok = true, value = { resolved = {}, count = 0 } }
    end
    local record, problem = readRecord(value)
    if record == nil then
        if problem == "NewerData" then
            return { ok = false, reason = "NewerData" }
        end
        return { ok = false, reason = "Corrupt" }
    end
    local zone = readZone(record.zones[TransactionFormat.ZONE])
    local resolved: { TransactionTypes.PastTrade } = {}
    for id, recorded in zone.resolved do
        table.insert(resolved, { id = id, outcome = recorded.outcome, n = recorded.n })
    end
    table.sort(resolved, function(a: TransactionTypes.PastTrade, b: TransactionTypes.PastTrade): boolean
        return a.n < b.n
    end)
    return {
        ok = true,
        value = { resolved = resolved, count = zone.count, pending = zone.pending, foreign = zone.foreign },
    }
end

return listTrades
