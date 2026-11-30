-- Every record the player store holds, read from the service itself (no server, no cache), with
-- its zone `tx` narrowed. A stored value that is not a record is reported.
local TradeTypes = require("./TradeTypes")
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local TransferFormat = require("../transfers/TransferFormat")
local WorldTypes = require("../sim/WorldTypes")
local readRecord = require("../../src/core/record/readRecord")
local readZone = require("../../src/modules/transactions/readZone")

local function readTrades(world: WorldTypes.World, violations: { TradeTypes.Violation }): { TradeTypes.Stored }
    local stored: { TradeTypes.Stored } = {}
    for _, key in world.backend.keys(TransferFormat.PLAYER_STORE) do
        local record = readRecord((world.backend.read(TransferFormat.PLAYER_STORE, key)))
        if record == nil then
            table.insert(violations, { id = "CHECK", rule = "a stored value is not a record", detail = key })
        else
            table.insert(stored, {
                name = "player/" .. key,
                record = record,
                zone = readZone(record.zones[TransactionFormat.ZONE]),
            })
        end
    end
    return stored
end

return readTrades
