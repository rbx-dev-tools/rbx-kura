-- What the records of a transaction hold about it, for a transaction that settled as
-- `unresolved` (design 11.4, step 4). Yields. A record this server holds answers from its last
-- saved write; any other is read fresh from the service. Returns the first outcome a record
-- holds, or nil while none says.
--
-- One record is enough: an outcome recorded in a key never changes, and a transaction that one
-- participant applied is applied by every other, or still stored there under its commit
-- decision, while one that a participant aborted is applied by none (the properties
-- `AllOrNothing` and `ReportMatchesKeys` of spec/Transfer.tla).
--
-- An id is looked for on every instance of the group (design 36): a key of another store that
-- holds the same name cannot hold an outcome of this transaction, whose id is unique.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local readZone = require("./readZone")
local readRecord = Kura.internal.readRecord
local safeRun = Kura.internal.safeRun

-- What one instance holds about the transaction for the record of an id.
local function outcomeOn(host: Kura.Host, id: string, participant: Kura.Id): TransactionTypes.Outcome?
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
    local outcome: TransactionTypes.Outcome? = if recorded ~= nil then recorded.outcome else nil
    return outcome
end

local function outcomeOf(state: TransactionTypes.State, id: string, ids: { Kura.Id }): TransactionTypes.Outcome?
    for _, participant in ids do
        for _, member in state.members do
            local outcome: TransactionTypes.Outcome? = outcomeOn(member.host, id, participant)
            if outcome ~= nil then
                return outcome
            end
        end
    end
    return nil
end

return outcomeOf
