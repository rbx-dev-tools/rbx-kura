-- Every record the stores of players and worlds hold, read from the service itself (no server, no cache), with
-- its zone `tx` narrowed. A stored value that is not a record is reported.
local TradeTypes = require("./TradeTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local TransferFormat = require("../transfers/TransferFormat")
local WorldTypes = require("../sim/WorldTypes")
local readRecord = require("../../src/core/record/readRecord")
local readZone = require("../../modules/transactions/readZone")

local function readTrades(world: WorldTypes.World, violations: { TradeTypes.Violation }): { TradeTypes.Stored }
    local stored: { TradeTypes.Stored } = {}
    for _, place in TransferFormat.RECORD_STORES do
        for _, key in world.backend.keys(place.store) do
            local record = readRecord((world.backend.read(place.store, key)))
            if record == nil then
                table.insert(violations, { id = "CHECK", rule = "a stored value is not a record", detail = key })
            else
                table.insert(stored, {
                    name = place.prefix .. key,
                    record = record,
                    zone = readZone(record.zones[TransactionFormat.ZONE]),
                })
            end
        end
    end
    return stored
end

return readTrades
