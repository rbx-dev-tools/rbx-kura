-- What the records of a transaction hold about it, for a transaction that settled as
-- `unresolved` (design 11.4, step 4). Yields. A record this server holds answers from its last
-- saved write; any other is read fresh from the service. Returns the first outcome a record
-- holds, or nil while none says.
--
-- One record is enough: an outcome recorded in a key never changes, and a transaction that one
-- participant applied is applied by every other, or still stored there under its commit
-- decision, while one that a participant aborted is applied by none (the properties
-- `AllOrNothing` and `ReportMatchesKeys` of spec/Transfer.tla).
local PlayerDataTypes = require("../../PlayerDataTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local readRecord = require("../../core/record/readRecord")
local readZone = require("./readZone")
local safeRun = require("../../libraries/safeRun")

local function outcomeOf(
    state: TransactionTypes.State,
    id: string,
    ids: { PlayerDataTypes.Id }
): TransactionTypes.Outcome?
    local host = state.host
    for _, participant in ids do
        local record = host.recordOf(participant)
        local session = host.sessionOf(record)
        local zone: unknown = nil
        if session ~= nil then
            zone = host.zone(session, TransactionFormat.ZONE)
        else
            local place = host.locate(record)
            if place ~= nil then
                safeRun(function()
                    local stored = readRecord((host.services.dataStores.getFresh(place.store, place.key)))
                    if stored ~= nil then
                        zone = stored.zones[TransactionFormat.ZONE]
                    end
                end)
            end
        end
        local recorded = readZone(zone).resolved[id]
        if recorded ~= nil then
            return recorded.outcome
        end
    end
    return nil
end

return outcomeOf
